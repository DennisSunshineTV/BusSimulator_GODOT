class_name OsmExtract
extends RefCounted
## Zusammengeführter OpenStreetMap-Ausschnitt mit lokalen Koordinaten.


class Way:
	extends RefCounted
	var id: int
	var nodes: PackedInt64Array
	var tags: Dictionary

	func tag(key: String) -> String:
		return tags.get(key, "")

	func is_closed() -> bool:
		return nodes.size() > 3 and nodes[0] == nodes[-1]


class Relation:
	extends RefCounted
	var id: int
	var tags: Dictionary
	## Je Mitglied: [type, ref, role]
	var members: Array[Array]

	func tag(key: String) -> String:
		return tags.get(key, "")


## Fläche mit Außenring und Löchern.
class Area:
	extends RefCounted
	var id: int
	var tags: Dictionary
	var outer: PackedVector2Array
	var holes: Array[PackedVector2Array] = []

	func tag(key: String) -> String:
		return tags.get(key, "")


var positions: Dictionary[int, Vector2] = {}
var node_tags: Dictionary[int, Dictionary] = {}
var ways: Dictionary[int, Way] = {}
var relations: Dictionary[int, Relation] = {}

var _next_added: int = -1


static func load_directory(directory: String, projection: GeoProjection) -> OsmExtract:
	var extract: OsmExtract = OsmExtract.new()
	for file_name: String in DirAccess.get_files_at(directory):
		if file_name.ends_with(".json"):
			var text: String = FileAccess.get_file_as_string(directory.path_join(file_name))
			var parsed: Dictionary = JSON.parse_string(text)
			var elements: Array = parsed["elements"]
			for element: Dictionary in elements:
				extract._add(element, projection)
	return extract


## Neuer Knoten, den es in OSM nicht gibt; seine Kennung ist negativ.
func add_node(position: Vector2) -> int:
	var id: int = _next_added
	_next_added -= 1
	positions[id] = position
	return id


func line_of(way: Way) -> PackedVector2Array:
	var line: PackedVector2Array = []
	for node: int in way.nodes:
		if positions.has(node):
			line.append(positions[node])
	return line


## Geschlossene Wege und Multipolygone als Flächen.
func areas() -> Array[Area]:
	var result: Array[Area] = []
	for way: Way in ways.values():
		if way.is_closed() and not way.tags.is_empty():
			result.append(_create_area(way.id, way.tags, line_of(way)))
	for relation: Relation in relations.values():
		if relation.tag("type") != "multipolygon":
			continue
		var holes: Array[PackedVector2Array] = _rings(relation, "inner")
		for outer: PackedVector2Array in _rings(relation, "outer"):
			var area: Area = _create_area(relation.id, relation.tags, outer)
			for hole: PackedVector2Array in holes:
				if Geometry2D.is_point_in_polygon(hole[0], outer):
					area.holes.append(hole)
			result.append(area)
	return result


func _add(element: Dictionary, projection: GeoProjection) -> void:
	var id: int = element["id"]
	var tags: Dictionary = element.get("tags", {})
	match element["type"]:
		"node":
			var latitude: float = element["lat"]
			var longitude: float = element["lon"]
			positions[id] = projection.project(latitude, longitude)
			if not tags.is_empty():
				node_tags[id] = tags
		"way":
			var way: Way = Way.new()
			way.id = id
			way.tags = tags
			for node: int in element["nodes"] as Array:
				way.nodes.append(node)
			ways[id] = way
		"relation":
			var relation: Relation = Relation.new()
			relation.id = id
			relation.tags = tags
			for member: Dictionary in element["members"] as Array:
				relation.members.append([member["type"], int(member["ref"] as float), member["role"]])
			relations[id] = relation


func _create_area(id: int, tags: Dictionary, ring: PackedVector2Array) -> Area:
	var area: Area = Area.new()
	area.id = id
	area.tags = tags
	if ring.size() > 1 and ring[0].is_equal_approx(ring[-1]):
		ring.remove_at(ring.size() - 1)
	area.outer = ring
	return area


## Fügt die Wege einer Rolle zu geschlossenen Ringen zusammen. Am Kartenrand
## unvollständige Ringe werden über die offene Seite geschlossen.
func _rings(relation: Relation, role: String) -> Array[PackedVector2Array]:
	var open: Array[PackedInt64Array] = []
	for member: Array in relation.members:
		var member_id: int = member[1]
		if member[0] == "way" and member[2] == role and ways.has(member_id):
			open.append(ways[member_id].nodes.duplicate())
	var rings: Array[PackedVector2Array] = []
	while not open.is_empty():
		var chain: PackedInt64Array = open.pop_back()
		var extended: bool = true
		while extended and chain[0] != chain[-1]:
			extended = false
			for index: int in open.size():
				var other: PackedInt64Array = open[index]
				if other[-1] == chain[-1]:
					other.reverse()
				if other[0] == chain[-1]:
					chain.append_array(other.slice(1))
					open.remove_at(index)
					extended = true
					break
		var ring: PackedVector2Array = []
		for node: int in chain:
			if positions.has(node):
				ring.append(positions[node])
		if ring.size() >= 3:
			rings.append(ring)
	return rings
