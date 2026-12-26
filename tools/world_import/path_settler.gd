class_name PathSettler
extends RefCounted
## Senkt Fußwege neben Teichen auf das Gelände ab. Das Ufer wird erst nach den Wegen geformt; ohne
## diesen Schritt blieben sie als Rampen darüber stehen.

const _REACH: float = 12.0
const _HOVERING: float = 0.6
const _ABOVE_GROUND: float = 0.15


## Liefert die Zahl der abgesenkten Wege.
static func settle(world: WorldData) -> int:
	var count: int = 0
	for basin: BasinData in world.basins:
		if basin.kind != BasinData.Kind.POND:
			continue
		basin.update_bounds()
		var near: Rect2 = basin.bounds.grow(_REACH)
		for segment: RoadSegment in world.roads:
			if segment.is_drivable() or segment.bridge or segment.tunnel:
				continue
			if segment.road_class != WorldTypes.RoadClass.STEPS and _lower(segment, near, world):
				count += 1
	return count


static func _lower(segment: RoadSegment, near: Rect2, world: WorldData) -> bool:
	const PASSES: int = 6
	var points: PackedVector3Array = segment.points
	var lowered: PackedInt32Array = []
	for number: int in points.size():
		var place: Vector2 = Vector2(points[number].x, points[number].z)
		var ground: float = world.height_at(place)
		if near.has_point(place) and points[number].y > ground + _HOVERING:
			points[number].y = ground + _ABOVE_GROUND
			lowered.append(number)
	if lowered.is_empty():
		return false
	for _pass: int in PASSES:
		for number: int in lowered:
			if number > 0 and number < points.size() - 1:
				points[number].y = (points[number - 1].y + points[number].y * 2.0 + points[number + 1].y) * 0.25
	segment.points = points
	return true
