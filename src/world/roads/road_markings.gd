class_name RoadMarkings
extends RefCounted
## Markierungsart einer Fahrbahn, wie road.gdshader sie zeichnet.

## THROUGH führt eine Straße über eine Kreuzung hinweg; RAMP hat nur Randlinien, und RAMP_EDGE führt
## eine davon an einer Gabelung entlang. TRUNK ist eine Autobahn ohne Standstreifen.
enum Style { NONE, TOWN, RURAL, MOTORWAY, BAYS, THROUGH_TOWN, THROUGH_RURAL, RAMP, RAMP_EDGE, TRUNK }

## Abstand, in dem [enum RoadLanes.Middle] im selben Wert wie die Markierungsart steht.
const _MIDDLE_STEP: float = 16.0
## Kürzere Stücke zwischen zwei Kreuzungen gehören für das Auge zur Kreuzung.
const _SHORTEST_PIECE: float = 9.0


## Markierung eines Straßenstücks für den Shader. Meterkurze Reste von Abbiegestreifen,
## Sperrflächen und Rampen zwischen zwei Kreuzungen bleiben frei.
static func of_road(geometry: RoadGeometry) -> float:
	var segment: RoadSegment = geometry.segment
	var style: Style = style_of(segment)
	var middle: RoadLanes.Middle = RoadLanes.middle_of(segment)
	var is_between: bool = segment.start_trim > 0.0 and segment.end_trim > 0.0
	if is_between and geometry.length() < _SHORTEST_PIECE:
		if style == Style.RAMP:
			style = Style.NONE
		if RoadLanes.inner_lines(segment, geometry.halves[0]).y > 0.05:
			middle = RoadLanes.Middle.OPEN
	return code(style, middle)


static func style_of(segment: RoadSegment) -> Style:
	if segment.road_class == WorldTypes.RoadClass.MOTORWAY:
		return Style.TRUNK if RoadLanes.is_trunk(segment) else Style.MOTORWAY
	if RoadLanes.has_centre_line(segment):
		return Style.TOWN if segment.in_town else Style.RURAL
	if segment.oneway and segment.road_class <= WorldTypes.RoadClass.MINOR and not segment.in_town:
		return Style.RAMP
	return Style.NONE


## Beides zusammen für den Shader.
static func code(style: Style, middle: RoadLanes.Middle) -> float:
	return style + middle * _MIDDLE_STEP
