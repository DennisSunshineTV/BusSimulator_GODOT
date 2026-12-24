class_name YardDeck
extends RefCounted
## Höhe der befestigten Höfe rund um eine Kachel. Die Decke liegt wie eine Fahrbahn über dem
## Gelände und schließt an Straßen und Gehwege bündig an. Alle Höfe rechnen mit denselben
## Straßenkanten, sonst entstünden an ihren Nähten Stufen.

## Der Import legt das Gelände unter Straßen 25 cm tiefer als die Fahrbahn.
const LIFT: float = 0.235
## Auf dieser Länge gleicht sich die Decke an die Straße an.
const _BLEND: float = 4.5
const _CELL: float = 6.0

var _world: WorldData
## Kanten an Straßen, je drei Einträge: von, bis und die Richtung zur Straße.
var _joints: PackedVector2Array = []
## Anfänge in [member _joints] je Feld, in dem sie wirken.
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(world: WorldData) -> void:
	_world = world


## Nimmt die Straßenkanten eines Hofs auf, die in [param area] wirken.
func add(yard: YardData, area: Rect2) -> void:
	for edge: int in yard.edges.size():
		if yard.edges[edge] != YardData.Edge.ROAD:
			continue
		var from: Vector2 = yard.outline[edge]
		var to: Vector2 = yard.outline[(edge + 1) % yard.outline.size()]
		if not Rect2(from, Vector2.ZERO).expand(to).grow(_BLEND).intersects(area, true):
			continue
		# In kurzen Stücken, damit lange schräge Kanten nicht jedes Feld ringsum belegen.
		var steps: int = maxi(1, ceili(from.distance_to(to) / _CELL))
		for step: int in steps:
			_add_joint(
				from.lerp(to, step / float(steps)), from.lerp(to, (step + 1) / float(steps)),
				yard.outward(edge)
			)


func _add_joint(from: Vector2, to: Vector2, out: Vector2) -> void:
	var box: Rect2 = Rect2(from, Vector2.ZERO).expand(to).grow(_BLEND)
	var low: Vector2i = Vector2i((box.position / _CELL).floor())
	var high: Vector2i = Vector2i((box.end / _CELL).floor())
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			var cell: Vector2i = Vector2i(x, y)
			if not _cells.has(cell):
				_cells[cell] = PackedInt32Array()
			_cells[cell].append(_joints.size())
	_joints.append(from)
	_joints.append(to)
	_joints.append(out)


## [param ground] liefert die Höhe von Fahrbahn und Gehweg.
func height_at(place: Vector2, ground: GroundLevel) -> float:
	var height: float = _world.surface_height_at(place) + LIFT
	var best: float = _BLEND
	var closest: Vector2 = place
	var out: Vector2 = Vector2.ZERO
	for joint: int in _joints_near(place):
		var candidate: Vector2 = Geometry2D.get_closest_point_to_segment(
			place, _joints[joint], _joints[joint + 1]
		)
		var distance: float = candidate.distance_to(place)
		if distance < best:
			best = distance
			closest = candidate
			out = _joints[joint + 2]
	if best < _BLEND:
		height = lerpf(_edge_height(closest, out, ground), height, smoothstep(0.0, _BLEND, best))
	return height


## Ob die Stelle auf einer Kante zur Straße liegt.
func is_joint(place: Vector2) -> bool:
	const TOLERANCE: float = 0.004
	for joint: int in _joints_near(place):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
			place, _joints[joint], _joints[joint + 1]
		)
		if closest.distance_to(place) < TOLERANCE:
			return true
	return false


func _joints_near(place: Vector2) -> PackedInt32Array:
	return _cells.get(Vector2i((place / _CELL).floor()), PackedInt32Array())


## Höhe von Fahrbahn oder Gehweg gleich hinter einer Kante.
func _edge_height(place: Vector2, out: Vector2, ground: GroundLevel) -> float:
	const PROBE: float = 0.15
	const STEP: float = 0.004
	var beyond: Vector2 = place + out * PROBE
	var level: float = _world.surface_height_at(beyond)
	var edge: float = maxf(ground.road_height_at(beyond), ground.height_at(beyond))
	return edge - STEP if edge > level + 0.02 else level + LIFT
