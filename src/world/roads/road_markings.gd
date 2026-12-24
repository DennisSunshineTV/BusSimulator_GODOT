class_name RoadMarkings
extends RefCounted
## Markierungsart einer Fahrbahn, wie road.gdshader sie zeichnet.

## Die letzten beiden führen eine Straße über eine Kreuzung hinweg.
enum Style { NONE, TOWN, RURAL, MOTORWAY, BAYS, THROUGH_TOWN, THROUGH_RURAL }

const _MARKED: Array[WorldTypes.RoadClass] = [WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR]


static func style_of(segment: RoadSegment) -> Style:
	if segment.road_class == WorldTypes.RoadClass.MOTORWAY:
		return Style.MOTORWAY
	if segment.road_class in _MARKED and segment.lanes >= 2 and not segment.oneway:
		return Style.TOWN if segment.in_town else Style.RURAL
	return Style.NONE
