class_name RoadFixture
extends RefCounted
## Gedachte Straßen und ihr Höhenverlauf für Tests.


static func road(
	road_class: WorldTypes.RoadClass, points: PackedVector3Array, start_node: int = 0, end_node: int = 1
) -> RoadSegment:
	var segment: RoadSegment = RoadSegment.new()
	segment.road_class = road_class
	segment.points = points
	segment.start_node = start_node
	segment.end_node = end_node
	segment.width = 6.5
	segment.lanes = 2
	segment.speed_limit = 70
	return segment


## Gerade Straße mit einem Stützpunkt alle [param step] Meter.
static func straight(
	road_class: WorldTypes.RoadClass, from: Vector3, to: Vector3, step: float = 5.0
) -> RoadSegment:
	return road(road_class, line(from, to, step))


static func line(from: Vector3, to: Vector3, step: float = 5.0) -> PackedVector3Array:
	var result: PackedVector3Array = []
	var steps: int = maxi(1, ceili(from.distance_to(to) / step))
	for index: int in steps + 1:
		result.append(from.lerp(to, index / float(steps)))
	return result


## Nimmt eine Straße in das Netz der Höhen auf. [param first] und [param last] sind Stützpunkte, die
## sie mit anderen Straßen teilt, sonst -1. [param ground] liefert die Geländehöhe je Ort.
static func lay(
	profile: RoadProfile, segment: RoadSegment, ground: Callable, first: int = -1, last: int = -1
) -> PackedInt32Array:
	var samples: PackedInt32Array = []
	for index: int in segment.points.size():
		var place: Vector2 = Vector2(segment.points[index].x, segment.points[index].z)
		if index == 0 and first >= 0:
			samples.append(first)
		elif index == segment.points.size() - 1 and last >= 0:
			samples.append(last)
		else:
			samples.append(profile.add_sample(place, ground.call(place) as float, segment))
		if index > 0:
			profile.connect_samples(samples[-2], samples[-1], segment)
	return samples


## Größter Knick der Steigung entlang einer Reihe von Stützpunkten.
static func sharpest_kink(profile: RoadProfile, samples: PackedInt32Array) -> float:
	var sharpest: float = 0.0
	var before: float = NAN
	for index: int in range(1, samples.size()):
		var slope: float = (
			(profile.heights[samples[index]] - profile.heights[samples[index - 1]])
			/ profile.positions[samples[index]].distance_to(profile.positions[samples[index - 1]])
		)
		if not is_nan(before):
			sharpest = maxf(sharpest, absf(slope - before))
		before = slope
	return sharpest
