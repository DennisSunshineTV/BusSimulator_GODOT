class_name StopPlacer
extends RefCounted
## Sucht für eine Haltestelle das nächste Stück Straße außerhalb von Kreuzungen, an dem ein Bus
## halten kann.


class Spot:
	extends RefCounted
	## Stelle am Fahrbahnrand.
	var position: Vector2
	## Zur Fahrbahn hin.
	var facing: Vector2
	var segment: RoadSegment
	var side: float
	## Ein Haus steht dort, wo die Fahrgäste warten müssten.
	var is_cramped: bool


## Eine Linie in den Angaben zu einem Abschnitt.
const LINE: int = 4
## Freie Strecke hinter und vor dem Mast.
const _BEHIND: float = 10.0
const _AHEAD: float = 2.6
const _STEP: float = 1.0
## Ein Umweg über Zufahrten lohnt erst, wenn sonst nichts in der Nähe ist.
const _SERVICE_PENALTY: float = 12.0
## So weit rückt eine Haltestelle auch in eine andere Straße, wenn hinter dem Bord ein Haus steht.
const _CRAMPED_PENALTY: float = 16.0

var _edges: EdgeIndex
var _owners: Array[RoadSegment]
var _houses: BuildingCollector


func _init(edges: EdgeIndex, owners: Array[RoadSegment], houses: BuildingCollector) -> void:
	_edges = edges
	_owners = owners
	_houses = houses


## Nächste geeignete Stelle, deren Straße auf derselben Seite liegt wie [param facing], oder
## [code]null[/code].
func find(place: Vector2, facing: Vector2) -> Spot:
	return _search(place, facing, {})


## Wie [method find], aber nur auf den Fahrspuren der Linien, die hier halten: je Abschnitt 1 für
## die Richtung seiner Punkte, 2 für die Gegenrichtung, dazu ab [constant LINE] die Zahl der Linien.
func find_on_lanes(place: Vector2, lanes: Dictionary) -> Spot:
	return null if lanes.is_empty() else _search(place, Vector2.ZERO, lanes)


## Steht dort überall ein Haus am Bord, darf die Haltestelle in ihrer Straße ein Stück weiter rücken,
## solange dort noch alle Linien vorbeikommen.
func _search(place: Vector2, facing: Vector2, lanes: Dictionary) -> Spot:
	const REACH: float = 45.0
	const FAR_REACH: float = 100.0
	var spot: Spot = _nearest(place, facing, lanes, REACH, null)
	if spot == null or not spot.is_cramped or spot.segment.name.is_empty():
		return spot
	var other: Spot = _nearest(place, facing, lanes, FAR_REACH, spot.segment)
	return spot if other == null or other.is_cramped else other


## Mit [param street] zählt nur die Straße dieses Abschnitts, und Engstellen kommen zuletzt.
func _nearest(
	place: Vector2, facing: Vector2, lanes: Dictionary, reach: float, street: RoadSegment
) -> Spot:
	const SAME_WAY: float = 0.6
	var best: float = reach
	var spot: Spot = null
	var seen: Dictionary[RoadSegment, bool] = {}
	@warning_ignore("integer_division")
	var least: int = lanes.get(street, 0) / LINE * LINE
	for edge: int in _edges.near(place, reach):
		var segment: RoadSegment = _owners[_edges.owners[edge]]
		if seen.has(segment) or segment.bridge or segment.tunnel:
			continue
		seen[segment] = true
		var served: int = lanes.get(segment, 0 if not lanes.is_empty() else 3)
		if served == 0:
			continue
		if street != null and (segment.name != street.name or served < least):
			continue
		var geometry: RoadGeometry = RoadGeometry.create(segment)
		var length: float = geometry.length()
		var penalty: float = _SERVICE_PENALTY if segment.road_class == WorldTypes.RoadClass.SERVICE else 0.0
		for side: float in [-1.0, 1.0] as Array[float]:
			# Rechtsverkehr: Rechts der Straße fährt der Bus in Richtung ihrer Punkte.
			if served & (1 if side > 0.0 else 2) == 0:
				continue
			var at: float = _BEHIND if side > 0.0 else _AHEAD
			while at <= length - (_AHEAD if side > 0.0 else _BEHIND):
				var border: Vector3 = geometry.sample(at, side * geometry.half_at(at))
				var across: Vector3 = geometry.across(at).normalized() * -side
				var inward: Vector2 = Vector2(across.x, across.z)
				var cost: float = place.distance_to(Vector2(border.x, border.z)) + penalty
				var is_cramped: bool = cost < best and _is_cramped(geometry, at, side)
				if is_cramped:
					cost += _CRAMPED_PENALTY if street == null else reach
				if cost < best and (facing == Vector2.ZERO or inward.dot(facing) > SAME_WAY):
					best = cost
					spot = Spot.new()
					spot.position = Vector2(border.x, border.z)
					spot.facing = inward
					spot.segment = segment
					spot.side = side
					spot.is_cramped = is_cramped
				at += _STEP
	return spot


## Ob neben dem Bus ein Haus auf dem Warteplatz stünde.
func _is_cramped(geometry: RoadGeometry, at: float, side: float) -> bool:
	const ALONG: PackedFloat32Array = [-9.0, -7.5, -6.0, -4.5, -3.0, -1.5, 0.0, 1.5]
	const HALF_PLATFORM: float = 0.85
	for along: float in ALONG:
		var station: float = at + along * side
		var place: Vector3 = geometry.sample(station, side * (geometry.half_at(station) + HALF_PLATFORM))
		if not _houses.is_free(Vector2(place.x, place.z), HALF_PLATFORM):
			return true
	return false
