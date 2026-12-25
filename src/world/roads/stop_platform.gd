class_name StopPlatform
extends RefCounted
## Warteplatz einer Haltestelle: erhöhter Bord, Stellung des Busses und Platz für die Wartehalle.
##
## Lagen zählen vom Mast aus, nach vorn in Fahrtrichtung und nach außen ab dem Bordstein.

const SHELTER_LENGTH: float = 4.2
const SHELTER_DEPTH: float = 1.5
## Mitte der Wartehalle hinter dem Mast.
const SHELTER_BEHIND: float = 3.6
## Breite, wo der Gehweg fehlt oder schmaler als [constant _LEAST_WIDTH] ist.
const _WIDTH: float = 2.0
const _LEAST_WIDTH: float = 1.2
const _NARROWEST: float = 0.6
## Der Bus hält mit der ersten Tür am Mast.
const _BEHIND: float = 15.0
const _AHEAD: float = 2.0
const _LEAST_LENGTH: float = 9.0
const _DOOR_BEHIND: float = 0.6
## So weit rückt der Mast mindestens vom Straßenende ab.
const _LEAST_TO_END: float = 2.4

var stop: BusStop
var geometry: RoadGeometry
## Nummer in [member WorldIndex.geometries].
var number: int
## Lage des Masts entlang der Straße und ihre Seite: 1 rechts, -1 links.
var distance: float
var side: float
## Der erhöhte Bord entlang der Straße.
var from: float
var to: float
## Stelle der vorderen Bustür.
var door: float
var width: float
## Ob der Warteplatz eigens angelegt ist, statt auf dem Gehweg zu liegen.
var is_widened: bool
var has_shelter: bool

## Breite des Gehwegs, der an beiden Enden anschließt.
var _usual_width: float


## Warteplatz an der Straße oder [code]null[/code], wenn keine in der Nähe ist.
static func create(p_stop: BusStop, index: WorldIndex) -> StopPlatform:
	const REACH: float = 9.0
	var spot: RoadSpot = index.road_spot(Vector2(p_stop.position.x, p_stop.position.z), REACH)
	if spot == null:
		return null
	var platform: StopPlatform = StopPlatform.new()
	platform.stop = p_stop
	platform.geometry = spot.geometry
	platform.number = spot.number
	var margin: float = minf(_LEAST_TO_END, spot.geometry.length() * 0.5)
	platform.distance = clampf(spot.distance, margin, spot.geometry.length() - margin)
	platform.side = 1.0 if spot.offset > 0.0 else -1.0
	var segment: RoadSegment = spot.geometry.segment
	platform.width = segment.sidewalk_right if platform.side > 0.0 else segment.sidewalk_left
	platform._usual_width = platform.width
	platform.is_widened = platform.width < _LEAST_WIDTH
	if platform.is_widened:
		platform.width = _WIDTH
	platform._fit_length()
	if platform.is_widened:
		platform._avoid_buildings(index)
	platform.has_shelter = p_stop.shelter and _is_free(platform._shelter_area(0.2), index)
	return platform


## Kurz hinter einer Kreuzung reicht der erhöhte Bord dafür weiter nach vorn. Am Straßenende
## bleibt er normal hoch, damit er an die Kreuzung passt.
func _fit_length() -> void:
	var length: float = geometry.length()
	var room: float = distance if side > 0.0 else length - distance
	var ahead: float = maxf(_AHEAD, _LEAST_LENGTH + KerbPlan.SLOPE - room)
	from = maxf(distance - (_BEHIND if side > 0.0 else ahead), KerbPlan.SLOPE)
	to = minf(distance + (ahead if side > 0.0 else _BEHIND), length - KerbPlan.SLOPE)
	door = clampf(distance - side * _DOOR_BEHIND, from, to)


## Wo ein Haus zu dicht an der Straße steht, wird der Platz schmaler, sonst hinten kürzer.
func _avoid_buildings(index: WorldIndex) -> void:
	const MOST_CUTS: int = 10
	const CUT: float = 1.0
	for _cut: int in MOST_CUTS:
		for step: int in 5:
			width = _WIDTH - step * 0.2
			if _is_free(_platform_area(0.1), index):
				return
		if side > 0.0:
			from = minf(from + CUT, door)
		else:
			to = maxf(to - CUT, door)
	width = _NARROWEST


static func _is_free(outline: PackedVector2Array, index: WorldIndex) -> bool:
	for corner: Vector2 in outline:
		if index.is_inside_building(corner):
			return false
	return true


## Breite an einer Stelle der Straße. An den Enden läuft der Warteplatz in den Gehweg aus; ohne
## Gehweg senkt er sich dort bis auf die Fahrbahn.
func width_at(at: float) -> float:
	var past: float = maxf(from - at, at - to)
	return lerpf(width, _usual_width, clampf(past / KerbPlan.SLOPE, 0.0, 1.0))


## Fahrtrichtung, waagerecht.
func ahead_at(along: float) -> Vector3:
	var out: Vector3 = outward_at(along)
	return Vector3(out.z, 0.0, -out.x)


## Von der Fahrbahn weg.
func outward_at(along: float) -> Vector3:
	return (geometry.across(distance + side * along) * side).normalized()


## Standfläche [param along] Meter vor dem Mast und [param beyond] Meter hinter dem Bordstein.
func place_at(along: float, beyond: float) -> Vector3:
	var at: float = distance + side * along
	var place: Vector3 = geometry.sample(at, side * (geometry.half_at(at) + beyond))
	var past: float = maxf(from - at, at - to)
	var kerb: float = lerpf(KerbPlan.RAISED, 1.0, clampf(past / KerbPlan.SLOPE, 0.0, 1.0))
	place.y = geometry.sample(at, 0.0).y
	var walk: float = width_at(at)
	return place + Vector3.UP * RoadsideMesher.walk_height(walk, kerb, minf(beyond, walk))


## Abstand des Masts vom Bordstein; er steht hinter dem Leitstreifen.
func mast_offset() -> float:
	return clampf(width - 0.35, 0.5, 1.2)


## Grundflächen, die von Bewuchs und Zäunen frei bleiben.
func areas(margin: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	if is_widened:
		result.append(_platform_area(margin))
	if has_shelter:
		result.append(_shelter_area(margin))
	return result


func _platform_area(margin: float) -> PackedVector2Array:
	const PARTS: int = 6
	var stations: PackedFloat32Array = [from - KerbPlan.SLOPE]
	for step: int in PARTS + 1:
		stations.append(lerpf(from, to, step / float(PARTS)))
	stations.append(to + KerbPlan.SLOPE)
	var outline: PackedVector2Array = []
	for corner: int in stations.size() * 2:
		var is_outside: bool = corner >= stations.size()
		var at: float = stations[stations.size() * 2 - 1 - corner if is_outside else corner]
		var place: Vector3 = geometry.sample(
			at, side * (geometry.half_at(at) + (width_at(at) + margin if is_outside else 0.0))
		)
		outline.append(Vector2(place.x, place.z))
	return outline


func _shelter_area(margin: float) -> PackedVector2Array:
	var center: Vector3 = place_at(-SHELTER_BEHIND, width)
	var ahead: Vector3 = ahead_at(-SHELTER_BEHIND) * (SHELTER_LENGTH * 0.5 + 0.15 + margin)
	var out: Vector3 = outward_at(-SHELTER_BEHIND) * (SHELTER_DEPTH + margin)
	var outline: PackedVector2Array = []
	for corner: Vector3 in [
		center - ahead, center + ahead, center + ahead + out, center - ahead + out
	] as Array[Vector3]:
		outline.append(Vector2(corner.x, corner.z))
	return outline
