class_name CoachInterior
extends RefCounted
## Innenraum des Reisebusses: Hochboden, Treppen und Gepäckablagen.

const FLOOR_START: float = 2.35
const _STAIR_FROM: float = 6.28
const _STAIR_TO: float = 7.12

var _plan: BodyPlan
var _spec: BusSpec
var _parts: PartSet
## Station, an der der Fahrgastraum endet.
var _end: float


static func build(plan: BodyPlan, parts: PartSet, end: float) -> void:
	var interior: CoachInterior = CoachInterior.new()
	interior._plan = plan
	interior._spec = plan.spec
	interior._parts = parts
	interior._end = end
	interior._add_floor()
	interior._add_luggage_racks()


func _add_floor() -> void:
	var y: float = _spec.floor_height
	InteriorMesher.add_floor_area(_plan, _parts, -1.22, 0.28, FLOOR_START, _end, y)
	InteriorMesher.add_floor_area(_plan, _parts, 0.28, 1.22, FLOOR_START, _STAIR_FROM, y)
	InteriorMesher.add_floor_area(_plan, _parts, 0.28, 1.22, _STAIR_TO, _end, y)
	InteriorMesher.add_floor_area(_plan, _parts, -1.22, 1.22, _plan.side_from, FLOOR_START, _spec.doors[0].bottom)
	InteriorMesher.add_end_plane(_parts, _plan.front, _spec.doors[0].bottom, _plan.z(_plan.side_from), true)
	# Vorderer Aufgang: vom Einstieg quer hinauf, dann im Gang nach hinten.
	_add_stairs(Vector2(1.21, 0.2), Vector2(0.86, 1.78), _spec.doors[0].bottom, _spec.driver_floor, true)
	_add_step_box(Vector2(-0.1, 0.45), Vector2(0.86, 1.78), _spec.driver_floor)
	_add_step_box(Vector2(-0.1, 1.2), Vector2(1.78, 2.0), _spec.driver_floor)
	_add_step_box(Vector2(-0.6, 1.2), Vector2(2.0, 2.18), 1.08)
	_add_step_box(Vector2(-0.6, 0.54), Vector2(2.18, 2.36), 1.215)
	# Neben der Stufe schließt der Boden über dem Radkasten an.
	_add_step_box(Vector2(0.54, 1.2), Vector2(2.18, 2.36), y, 1.17)
	# Mitteltreppe in den Einstiegsschacht.
	_add_stairs(Vector2(1.21, 0.28), Vector2(_STAIR_FROM, _STAIR_TO), _spec.doors[1].bottom, y, true)
	for station: float in [_STAIR_FROM, _STAIR_TO] as Array[float]:
		var inward: float = 0.012 if station == _STAIR_FROM else -0.012
		_parts.on(PartSet.PLASTIC).add_box(
			Vector3(0.76, (y + 0.3) * 0.5, _plan.z(station) - inward),
			Basis.from_scale(Vector3(0.5, (y - 0.3) * 0.5, 0.012)), InteriorMesher.WALL_LOW
		)
		var rail: PackedVector3Array = [
			Vector3(0.3, y, _plan.z(station) - inward * 3.0), Vector3(0.3, y + 0.9, _plan.z(station) - inward * 3.0),
			Vector3(1.18, y + 0.9, _plan.z(station) - inward * 3.0),
		]
		ShapeKit.pipe(_parts.on(PartSet.RAIL), ShapeKit.rounded_path(rail, 0.12), 0.016, 10, InteriorMesher.RAIL)


## Stufen, die von außen (x) nach innen ansteigen.
func _add_stairs(x: Vector2, stations: Vector2, low: float, high: float, has_edges: bool) -> void:
	var count: int = maxi(2, roundi((high - low) / 0.22))
	for step: int in count:
		var top: float = lerpf(low, high, (step + 1) / float(count + 1))
		var outer: float = lerpf(x.x, x.y, (step + 1) / float(count + 1))
		_add_step_box(Vector2(x.y - 0.02, outer), stations, top)
		if has_edges:
			_parts.on(PartSet.RAIL).add_box(
				Vector3(outer - 0.02, top + 0.002, _plan.z((stations.x + stations.y) * 0.5)),
				Basis.from_scale(Vector3(0.02, 0.003, (stations.y - stations.x) * 0.5 - 0.02)), InteriorMesher.RAIL
			)


func _add_step_box(x: Vector2, stations: Vector2, top: float, base: float = 0.31) -> void:
	_parts.on(PartSet.FLOOR).add_box(
		Vector3((x.x + x.y) * 0.5, (top + base) * 0.5, _plan.z((stations.x + stations.y) * 0.5)),
		Basis.from_scale(
			Vector3(absf(x.y - x.x) * 0.5, (top - base) * 0.5, (stations.y - stations.x) * 0.5)
		), InteriorMesher.RISER
	)


func _add_luggage_racks() -> void:
	var from: float = FLOOR_START + 0.35
	var to: float = _end - 0.35
	var height: float = _spec.window_top + 0.03
	for side: float in [-1.0, 1.0] as Array[float]:
		var place: Vector3 = Vector3(side * 0.945, height, _plan.z((from + to) * 0.5))
		ShapeKit.rounded_box(
			_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, place), Vector3(0.49, 0.07, to - from),
			0.03, InteriorMesher.WALL_HIGH, 3
		)
		ShapeKit.pipe(
			_parts.on(PartSet.STEEL),
			[
				Vector3(side * 0.74, height + 0.1, _plan.z(from)),
				Vector3(side * 0.74, height + 0.1, _plan.z(to)),
			], 0.012, 8, Color(0.7, 0.71, 0.72)
		)
		_parts.on(PartSet.CEILING_LIGHT).add_box(
			place + Vector3(-side * 0.18, -0.037, 0.0),
			Basis.from_scale(Vector3(0.012, 0.004, (to - from) * 0.5 - 0.05)), Color.WHITE
		)
