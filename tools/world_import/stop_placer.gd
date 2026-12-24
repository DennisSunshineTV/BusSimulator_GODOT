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


## Freie Strecke hinter und vor dem Mast.
const _BEHIND: float = 10.0
const _AHEAD: float = 2.6
const _STEP: float = 1.0
## Ein Umweg über Zufahrten lohnt erst, wenn sonst nichts in der Nähe ist.
const _SERVICE_PENALTY: float = 12.0

var _edges: EdgeIndex
var _owners: Array[RoadSegment]


func _init(edges: EdgeIndex, owners: Array[RoadSegment]) -> void:
	_edges = edges
	_owners = owners


## Nächste geeignete Stelle, deren Straße auf derselben Seite liegt wie [param facing], oder
## [code]null[/code].
func find(place: Vector2, facing: Vector2) -> Spot:
	return _search(place, facing, {})


## Wie [method find], aber nur auf den Fahrspuren der Linien, die hier halten: je Abschnitt 1 für
## die Richtung seiner Punkte, 2 für die Gegenrichtung.
func find_on_lanes(place: Vector2, lanes: Dictionary) -> Spot:
	return null if lanes.is_empty() else _search(place, Vector2.ZERO, lanes)


func _search(place: Vector2, facing: Vector2, lanes: Dictionary) -> Spot:
	const REACH: float = 45.0
	const SAME_WAY: float = 0.6
	var best: float = REACH
	var spot: Spot = null
	var seen: Dictionary[RoadSegment, bool] = {}
	for edge: int in _edges.near(place, REACH):
		var segment: RoadSegment = _owners[_edges.owners[edge]]
		if seen.has(segment) or segment.bridge or segment.tunnel:
			continue
		seen[segment] = true
		var served: int = lanes.get(segment, 0 if not lanes.is_empty() else 3)
		if served == 0:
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
				if cost < best and (facing == Vector2.ZERO or inward.dot(facing) > SAME_WAY):
					best = cost
					spot = Spot.new()
					spot.position = Vector2(border.x, border.z)
					spot.facing = inward
					spot.segment = segment
					spot.side = side
				at += _STEP
	return spot
