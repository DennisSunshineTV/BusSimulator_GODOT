class_name RoadAttributes
extends RefCounted
## Leitet Straßeneigenschaften aus OSM-Schlüsseln und deutschen Regelmaßen ab.

const _CLASSES: Dictionary[String, WorldTypes.RoadClass] = {
	"motorway": WorldTypes.RoadClass.MOTORWAY,
	"trunk": WorldTypes.RoadClass.MOTORWAY,
	"motorway_link": WorldTypes.RoadClass.LINK,
	"trunk_link": WorldTypes.RoadClass.LINK,
	"primary": WorldTypes.RoadClass.MAIN,
	"secondary": WorldTypes.RoadClass.MAIN,
	"primary_link": WorldTypes.RoadClass.MAIN,
	"secondary_link": WorldTypes.RoadClass.MAIN,
	"tertiary": WorldTypes.RoadClass.MINOR,
	"tertiary_link": WorldTypes.RoadClass.MINOR,
	"unclassified": WorldTypes.RoadClass.LOCAL,
	"residential": WorldTypes.RoadClass.LOCAL,
	"road": WorldTypes.RoadClass.LOCAL,
	"living_street": WorldTypes.RoadClass.LIVING,
	"pedestrian": WorldTypes.RoadClass.LIVING,
	"service": WorldTypes.RoadClass.SERVICE,
	"track": WorldTypes.RoadClass.TRACK,
	"cycleway": WorldTypes.RoadClass.PATH,
	"footway": WorldTypes.RoadClass.PATH,
	"path": WorldTypes.RoadClass.PATH,
	"bridleway": WorldTypes.RoadClass.PATH,
	"steps": WorldTypes.RoadClass.STEPS,
}
const _SURFACES: Dictionary[String, WorldTypes.Surface] = {
	"asphalt": WorldTypes.Surface.ASPHALT,
	"paved": WorldTypes.Surface.ASPHALT,
	"chipseal": WorldTypes.Surface.ASPHALT,
	"paving_stones": WorldTypes.Surface.PAVING,
	"sett": WorldTypes.Surface.COBBLE,
	"cobblestone": WorldTypes.Surface.COBBLE,
	"unhewn_cobblestone": WorldTypes.Surface.COBBLE,
	"concrete": WorldTypes.Surface.CONCRETE,
	"concrete:plates": WorldTypes.Surface.CONCRETE,
	"concrete:lanes": WorldTypes.Surface.CONCRETE,
	"metal": WorldTypes.Surface.CONCRETE,
	"gravel": WorldTypes.Surface.GRAVEL,
	"fine_gravel": WorldTypes.Surface.GRAVEL,
	"compacted": WorldTypes.Surface.GRAVEL,
	"pebblestone": WorldTypes.Surface.GRAVEL,
	"unpaved": WorldTypes.Surface.GRAVEL,
}
const _ARROWS: Dictionary[String, WorldTypes.Arrow] = {
	"left": WorldTypes.Arrow.LEFT,
	"slight_left": WorldTypes.Arrow.LEFT,
	"through": WorldTypes.Arrow.THROUGH,
	"right": WorldTypes.Arrow.RIGHT,
	"slight_right": WorldTypes.Arrow.RIGHT,
	"left;through": WorldTypes.Arrow.THROUGH_LEFT,
	"through;left": WorldTypes.Arrow.THROUGH_LEFT,
	"through;right": WorldTypes.Arrow.THROUGH_RIGHT,
	"through;slight_right": WorldTypes.Arrow.THROUGH_RIGHT,
	"merge_to_left": WorldTypes.Arrow.MERGE_LEFT,
	"merge_to_right": WorldTypes.Arrow.MERGE_RIGHT,
}
## Schlüssel, den Wege mit Linienverkehr beim Import erhalten.
const BUS_TAG: String = "bus_line"
## Mindestbreiten, damit zwei Busse aneinander vorbei- und einer um Kurven kommt.
const _BUS_ROAD: float = 6.0
const _BUS_LANE: float = 4.5
const _BUS_RING: float = 6.5


static func is_road(way: OsmExtract.Way) -> bool:
	return (
		_CLASSES.has(way.tag("highway"))
		and way.tag("area") != "yes"
		and way.tag("indoor") != "yes"
		and way.tag("tunnel") != "building_passage"
	)


static func create_segment(way: OsmExtract.Way) -> RoadSegment:
	var segment: RoadSegment = RoadSegment.new()
	segment.road_class = _CLASSES[way.tag("highway")]
	segment.surface = _surface_of(way, segment.road_class)
	segment.name = way.tag("name")
	segment.ref = way.tag("ref")
	segment.oneway = (
		way.tag("oneway") == "yes"
		or way.tag("junction") == "roundabout"
		or segment.road_class == WorldTypes.RoadClass.MOTORWAY
		or (segment.road_class == WorldTypes.RoadClass.LINK and way.tag("oneway") != "no")
	)
	segment.lanes = _lanes_of(way, segment)
	_set_arrows(way, segment)
	segment.width = _width_of(way, segment)
	segment.lit = way.tag("lit") == "yes"
	segment.bridge = way.tag("bridge") not in ["", "no"]
	segment.tunnel = way.tag("tunnel") not in ["", "no"]
	if way.tag("maxspeed").is_valid_int():
		segment.speed_limit = way.tag("maxspeed").to_int()
	else:
		segment.speed_limit = 0
	return segment


## Abschnitte mit gleichem Schlüssel dürfen zu einem zusammengefasst werden.
static func merge_key(way: OsmExtract.Way, segment: RoadSegment) -> String:
	return "|".join([
		segment.road_class, segment.surface, segment.width, segment.lanes, segment.oneway,
		segment.name, segment.ref, segment.speed_limit, segment.lit, segment.bridge,
		segment.tunnel, way.tag("layer"), way.tag("sidewalk"), way.tag("sidewalk:both"),
		way.tag("junction"), way.tag(BUS_TAG), segment.arrows_forward, segment.arrows_backward
	])


## Ob sich beide Richtungen unterscheiden. Solche Abschnitte dürfen nicht umgedreht werden.
static func is_lopsided(segment: RoadSegment) -> bool:
	var sidewalk: String = segment.get_meta(&"sidewalk", "")
	return (
		not segment.arrows_forward.is_empty() or not segment.arrows_backward.is_empty()
		or sidewalk in ["left", "right"]
	)


## Straßen mit drei Fahrstreifen haben in der Mitte einen Abbiegestreifen für eine Richtung.
static func _set_arrows(way: OsmExtract.Way, segment: RoadSegment) -> void:
	if segment.oneway:
		segment.arrows_forward = _arrows_of(way.tag("turn:lanes"), segment.lanes)
	elif segment.lanes == 3 and RoadLanes.has_centre_line(segment):
		if way.tag("lanes:backward") == "2":
			segment.arrows_backward = _arrows_of(way.tag("turn:lanes:backward"), 2)
		else:
			segment.arrows_forward = _arrows_of(way.tag("turn:lanes:forward"), 2)


## Ein Pfeil je Fahrstreifen von links nach rechts; leer, wenn es nur einen gibt.
static func _arrows_of(tag: String, lanes: int) -> PackedByteArray:
	var result: PackedByteArray = []
	var parts: PackedStringArray = tag.split("|")
	for lane: int in lanes if lanes > 1 else 0:
		var part: String = parts[lane] if lane < parts.size() else ""
		result.append(_ARROWS[part] if _ARROWS.has(part) else WorldTypes.Arrow.NONE)
	return result


static func _surface_of(
	way: OsmExtract.Way, road_class: WorldTypes.RoadClass
) -> WorldTypes.Surface:
	var tag: String = way.tag("surface")
	if _SURFACES.has(tag):
		return _SURFACES[tag]
	if not tag.is_empty():
		return WorldTypes.Surface.DIRT
	match road_class:
		WorldTypes.RoadClass.TRACK:
			match way.tag("tracktype"):
				"grade1": return WorldTypes.Surface.ASPHALT
				"grade2", "grade3": return WorldTypes.Surface.GRAVEL
			return WorldTypes.Surface.DIRT
		WorldTypes.RoadClass.PATH:
			match way.tag("highway"):
				"cycleway": return WorldTypes.Surface.ASPHALT
				"footway": return WorldTypes.Surface.PAVING
			return WorldTypes.Surface.DIRT
		WorldTypes.RoadClass.LIVING:
			return WorldTypes.Surface.PAVING
		WorldTypes.RoadClass.STEPS:
			return WorldTypes.Surface.CONCRETE
	return WorldTypes.Surface.ASPHALT


static func _lanes_of(way: OsmExtract.Way, segment: RoadSegment) -> int:
	if way.tag("lanes").is_valid_int():
		return clampi(way.tag("lanes").to_int(), 1, 6)
	match segment.road_class:
		WorldTypes.RoadClass.MOTORWAY:
			return 2
		WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR, WorldTypes.RoadClass.LOCAL:
			return 1 if segment.oneway else 2
	return 1


static func _width_of(way: OsmExtract.Way, segment: RoadSegment) -> float:
	var tag: String = way.tag("width").trim_suffix("m").strip_edges()
	if tag.is_valid_float() and tag.to_float() >= 1.0:
		return clampf(tag.to_float(), 1.0, 25.0)
	var usual: float = _usual_width(way, segment)
	if way.tags.has(BUS_TAG) and way.tag("junction") == "roundabout":
		return maxf(usual, _BUS_RING)
	if way.tags.has(BUS_TAG):
		return maxf(usual, _BUS_LANE if segment.oneway else _BUS_ROAD)
	return usual


static func _usual_width(way: OsmExtract.Way, segment: RoadSegment) -> float:
	match segment.road_class:
		WorldTypes.RoadClass.MOTORWAY:
			var section: Vector3 = RoadLanes.section_of(segment)
			return section.x + segment.lanes * section.y + section.z
		WorldTypes.RoadClass.LINK:
			return 5.5 if segment.lanes == 1 else segment.lanes * 3.5 + 1.0
		WorldTypes.RoadClass.MAIN:
			return 4.5 if segment.lanes == 1 else segment.lanes * 3.25
		WorldTypes.RoadClass.MINOR:
			return 4.0 if segment.lanes == 1 else segment.lanes * 3.0
		WorldTypes.RoadClass.LOCAL:
			return 3.8 if segment.oneway else 5.2
		WorldTypes.RoadClass.LIVING:
			return 4.8
		WorldTypes.RoadClass.SERVICE:
			return 5.0 if way.tag("service") == "parking_aisle" else 3.2
		WorldTypes.RoadClass.TRACK:
			return 2.8
	return 2.2 if way.tag("highway") == "cycleway" else 1.6
