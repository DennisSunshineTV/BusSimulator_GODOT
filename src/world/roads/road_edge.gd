class_name RoadEdge
extends RefCounted
## Rand einer Fahrbahn oder Kreuzung als Folge von Querschnitten.

const KERB_WIDTH: float = 0.15
const EDGING_WIDTH: float = 0.08

var line: PackedVector3Array = []
## Von der Fahrbahn weg; zwischen zwei Punkten der Straße etwas kürzer als 1.
var outward: PackedVector3Array = []
var sidewalks: PackedFloat32Array = []
var along: PackedFloat32Array = []
## Höhe des Bordsteins im Verhältnis zum normalen.
var kerbs: PackedFloat32Array = []
## Um so viel liegt der innere Rand der Rinne höher als der Bordstein; ohne Angabe gleich hoch.
var gutter_rises: PackedFloat32Array = []
## 1, wo ein Hof anschließt und die Böschung entfällt.
var joined: PackedByteArray = []
var character: StreetCharacter
## Wenn das Straßeninnere rechts der Linie liegt.
var is_mirrored: bool = false
var is_platform: bool = false
## Wenn sich der äußere Rand mit dem eines Nachbarstücks überschneidet.
var is_tangled: bool = false
## Stelle der vorderen Bustür, NAN ohne Haltestelle.
var door: float = NAN
## Breite des Banketts, das in das tiefer liegende Gelände ausläuft.
var verge: float = RoadsideMesher.VERGE


func has_sidewalk() -> bool:
	for width: float in sidewalks:
		if width > 0.0:
			return true
	return false


func at(index: int, lateral: float, height: float) -> Vector3:
	return line[index] + outward[index] * lateral + Vector3.UP * height


## Abstand vom Fahrbahnrand bis hinter die Einfassung des Gehwegs.
static func outer_width(sidewalk: float) -> float:
	return maxf(sidewalk, KERB_WIDTH + EDGING_WIDTH + 0.02)


## Richtung von der Fahrbahn weg an jedem Punkt einer Bordsteinkurve. An Knicken etwas länger
## als 1, damit Rinne und Gehweg gleich breit bleiben.
static func corner_directions(corner: PackedVector3Array) -> PackedVector3Array:
	const LONGEST: float = 1.4
	const SHORTEST: float = 0.02
	var headings: PackedVector3Array = []
	for index: int in corner.size() - 1:
		var step: Vector3 = corner[index + 1] - corner[index]
		step.y = 0.0
		if step.length() < SHORTEST:
			step = headings[-1] if index > 0 else corner[-1] - corner[0]
		headings.append(Vector3(step.x, 0.0, step.z).normalized())
	var directions: PackedVector3Array = []
	for index: int in corner.size():
		var before: Vector3 = headings[maxi(index - 1, 0)]
		var after: Vector3 = headings[mini(index, headings.size() - 1)]
		var middle: Vector3 = (before + after).normalized()
		var reach: float = minf(1.0 / maxf(middle.dot(after), 0.1), LONGEST)
		directions.append(Vector3(-middle.z, 0.0, middle.x) * reach)
	return directions


## Gehwegbreiten entlang einer Bordsteinkurve, gleichmäßig von einer Straße zur anderen.
static func corner_widths(corner: PackedVector3Array, ends: Vector2) -> PackedFloat32Array:
	var distances: PackedFloat32Array = distances_along(corner)
	var widths: PackedFloat32Array = []
	for distance: float in distances:
		widths.append(lerpf(ends.x, ends.y, distance / maxf(distances[-1], 0.001)))
	return widths


## In spitzen Ecken und engen Kehren kreuzt der äußere Rand sich selbst. Dort laufen alle
## Querschnitte im Kreuzungspunkt zusammen.
func untangle() -> void:
	const WINDOW: int = 18
	var reach: PackedFloat32Array = []
	var outer: PackedVector2Array = []
	for index: int in line.size():
		reach.append(outer_width(sidewalks[index]) if has_sidewalk() else verge)
		var place: Vector3 = line[index] + outward[index] * reach[index]
		outer.append(Vector2(place.x, place.z))
		if index > 0:
			var step: Vector3 = line[index] - line[index - 1]
			if (outer[index] - outer[index - 1]).dot(Vector2(step.x, step.z)) < 0.0:
				is_tangled = true
	var first: int = 0
	while is_tangled and first < line.size() - 2:
		for last: int in range(mini(first + WINDOW, line.size() - 2), first + 1, -1):
			var hit: Variant = Geometry2D.segment_intersects_segment(
				outer[first], outer[first + 1], outer[last], outer[last + 1]
			)
			if hit == null:
				continue
			var tip: Vector2 = hit
			for index: int in range(first + 1, last + 1):
				var away: Vector3 = Vector3(tip.x - line[index].x, 0.0, tip.y - line[index].z)
				outward[index] = away / reach[index]
			first = last
			break
		first += 1


## Fügt zwischen den Querschnitten [param step] und [param step] + 1 weitere ein, höchstens
## [param spacing] Meter auseinander.
func refine(step: int, spacing: float) -> void:
	var parts: int = ceili(line[step].distance_to(line[step + 1]) / spacing)
	for part: int in range(1, parts):
		var share: float = part / float(parts)
		# Hier liegt vor dem Einfügen noch der ursprüngliche nächste Querschnitt.
		var far: int = step + part
		line.insert(far, line[step].lerp(line[far], share))
		outward.insert(far, outward[step].lerp(outward[far], share))
		sidewalks.insert(far, lerpf(sidewalks[step], sidewalks[far], share))
		along.insert(far, lerpf(along[step], along[far], share))
		kerbs.insert(far, lerpf(kerbs[step], kerbs[far], share))
		joined.insert(far, joined[step] & joined[far])
		if not gutter_rises.is_empty():
			gutter_rises.insert(far, lerpf(gutter_rises[step], gutter_rises[far], share))


static func distances_along(points: PackedVector3Array) -> PackedFloat32Array:
	var distances: PackedFloat32Array = [0.0]
	for index: int in range(1, points.size()):
		distances.append(distances[-1] + points[index - 1].distance_to(points[index]))
	return distances
