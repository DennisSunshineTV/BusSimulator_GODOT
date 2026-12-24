class_name YardDeck
extends RefCounted
## Höhe eines befestigten Hofs. Die Decke liegt wie eine Fahrbahn über dem Gelände und schließt
## an Straßen und Gehwege bündig an.

## Der Import legt das Gelände unter Straßen 25 cm tiefer als die Fahrbahn.
const LIFT: float = 0.235
## Auf dieser Länge gleicht sich die Decke an die Straße an.
const _BLEND: float = 4.5

var _world: WorldData
var _ground: GroundLevel
## Kanten an Straßen, je drei Einträge: von, bis und die Richtung zur Straße.
var _joints: PackedVector2Array = []


## [param area] begrenzt, welche Straßenkanten berücksichtigt werden.
func _init(world: WorldData, ground: GroundLevel, yard: YardData, area: Rect2) -> void:
	_world = world
	_ground = ground
	var near: Rect2 = area.grow(_BLEND)
	for edge: int in yard.edges.size():
		if yard.edges[edge] != YardData.Edge.ROAD:
			continue
		var from: Vector2 = yard.outline[edge]
		var to: Vector2 = yard.outline[(edge + 1) % yard.outline.size()]
		if Rect2(from, Vector2.ZERO).expand(to).intersects(near, true):
			_joints.append(from)
			_joints.append(to)
			_joints.append(yard.outward(edge))


func height_at(place: Vector2) -> float:
	var height: float = _world.surface_height_at(place) + LIFT
	var best: float = _BLEND
	var closest: Vector2 = place
	var out: Vector2 = Vector2.ZERO
	for joint: int in range(0, _joints.size(), 3):
		var candidate: Vector2 = Geometry2D.get_closest_point_to_segment(
			place, _joints[joint], _joints[joint + 1]
		)
		var distance: float = candidate.distance_to(place)
		if distance < best:
			best = distance
			closest = candidate
			out = _joints[joint + 2]
	if best < _BLEND:
		height = lerpf(_edge_height(closest, out), height, smoothstep(0.0, _BLEND, best))
	return height


## Höhe von Fahrbahn oder Gehweg gleich hinter einer Kante.
func _edge_height(place: Vector2, out: Vector2) -> float:
	const PROBE: float = 0.15
	const STEP: float = 0.004
	var beyond: Vector2 = place + out * PROBE
	var ground: float = _world.surface_height_at(beyond)
	var edge: float = maxf(_ground.road_height_at(beyond), _ground.height_at(beyond))
	return edge - STEP if edge > ground + 0.02 else ground + LIFT


func at(place: Vector2) -> Vector3:
	return Vector3(place.x, height_at(place), place.y)
