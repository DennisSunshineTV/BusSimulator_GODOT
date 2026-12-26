class_name RoadLanes
extends RefCounted
## Einteilung einer Fahrbahn in Fahrstreifen.
##
## Zweistreifige Straßen haben in der Mitte zwei innere Linien, die gewöhnlich aufeinanderliegen.
## Wo die Fahrbahn breiter wird, laufen sie auseinander; dazwischen liegt eine Sperrfläche oder
## ein Abbiegestreifen.

## Was zwischen den inneren Linien liegt: eine Sperrfläche oder ein Abbiegestreifen in Richtung
## der Straßenpunkte oder dagegen. Auf Kreuzungen gibt es keine inneren Linien.
enum Middle { CLOSED, FORWARD, BACKWARD, OPEN }

## Querschnitt einer Autobahn: Randstreifen links, Fahrstreifen und Standstreifen rechts.
const MOTORWAY: Vector3 = Vector3(1.0, 3.75, 2.5)
## Autobahnähnliche Bundesstraßen sind schmaler und haben rechts nur einen Randstreifen.
const TRUNK: Vector3 = Vector3(0.35, 3.5, 0.5)
## So viel Platz bleibt mindestens zwischen einem Bus und dem Fahrbahnrand.
const _EDGE_ROOM: float = 0.35
## Straßen, deren engste Stelle schmalere Fahrstreifen ergäbe, haben keine Mittellinie.
const _LEAST_LANE: float = 2.3


## Ob es eine Bundesstraße mit getrennten Fahrbahnen ist, ausgebaut wie eine Autobahn.
static func is_trunk(segment: RoadSegment) -> bool:
	return segment.road_class == WorldTypes.RoadClass.MOTORWAY and segment.ref.begins_with("B ")


## Linker Randstreifen (x), Breite eines Fahrstreifens (y) und rechter Rand (z) einer Autobahn oder
## Bundesstraße.
static func section_of(segment: RoadSegment) -> Vector3:
	return TRUNK if is_trunk(segment) else MOTORWAY


## Ob eine Leitlinie die Fahrtrichtungen trennt.
static func has_centre_line(segment: RoadSegment) -> bool:
	if segment.road_class > WorldTypes.RoadClass.MINOR or segment.lanes < 2 or segment.oneway:
		return false
	return segment.width >= _LEAST_LANE * 2.0 or middle_of(segment) != Middle.CLOSED


static func middle_of(segment: RoadSegment) -> Middle:
	if segment.oneway:
		return Middle.CLOSED
	if segment.arrows_forward.size() > 1:
		return Middle.FORWARD
	return Middle.BACKWARD if segment.arrows_backward.size() > 1 else Middle.CLOSED


## Übliche Breite eines Fahrstreifens.
static func width_of(segment: RoadSegment) -> float:
	if segment.road_class == WorldTypes.RoadClass.MOTORWAY:
		return section_of(segment).y
	return segment.width / (segment.lanes if segment.oneway else maxi(segment.lanes, 2))


## Lage der inneren Linien links (x) und rechts (y) der Achse an einer Stelle mit der halben
## Breite [param half]. Einbahnstraßen gehören ganz der eigenen Richtung.
static func inner_lines(segment: RoadSegment, half: float) -> Vector2:
	if segment.oneway:
		return Vector2(-half, -half)
	var spread: float = maxf(half - width_of(segment), 0.0) if has_centre_line(segment) else 0.0
	return Vector2(-spread, spread) if spread > 0.01 else Vector2.ZERO


## Mitten der Fahrstreifen einer Richtung, aus Sicht des Fahrers von links nach rechts.
static func centers(segment: RoadSegment, half: float, is_forward: bool) -> PackedFloat32Array:
	var lane: float = width_of(segment)
	var result: PackedFloat32Array = []
	if segment.oneway:
		var is_motorway: bool = segment.road_class == WorldTypes.RoadClass.MOTORWAY
		var left: float = -half + (section_of(segment).x if is_motorway else 0.0)
		for number: int in segment.lanes:
			result.append(left + (number + 0.5) * lane)
		return result
	if middle_of(segment) == (Middle.FORWARD if is_forward else Middle.BACKWARD):
		result.append(0.0)
	result.append((half - lane * 0.5) * (1.0 if is_forward else -1.0))
	return result


## Wie weit ein Bus rechts der Achse fährt, in Richtung der Straßenpunkte positiv. Schmale
## Straßen befährt er mittig. Mit [param turns_left] nimmt er den Abbiegestreifen, falls es
## einen gibt.
static func bus_offset(segment: RoadSegment, half: float, is_forward: bool, turns_left: bool) -> float:
	var streams: PackedFloat32Array = centers(segment, half, is_forward)
	if streams.size() > 1:
		return streams[0 if turns_left else -1]
	if segment.oneway:
		return 0.0
	var lane: float = width_of(segment)
	var usual: float = clampf(lane - BusSpec.WIDTH * 0.5 - _EDGE_ROOM, 0.0, lane * 0.5)
	return maxf(half - lane + usual, 0.0) * (1.0 if is_forward else -1.0)
