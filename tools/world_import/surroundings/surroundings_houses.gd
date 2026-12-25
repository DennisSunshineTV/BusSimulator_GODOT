class_name SurroundingsHouses
extends RefCounted
## Häuser hinter dem Streifen von [OutskirtsBuilder] als einfache Körper. Ein Haus sind 20 Werte:
## Lage als Transform3D (12), Wandfarbe und Dachton (4), Länge, Breite, Traufhöhe, Firsthöhe (4).

const _LEAST_AREA: float = 42.0
## Steht auf dem Kopf der Dachfarbe, wenn das Haus Fenster hat.
const _BASEMENT: float = 1.5

## Haus, von dem aus eine Laterne die Wohnstraße davor beleuchtet.
const _LAMP_SHARE: int = 4
const _LAMP_HEIGHT: float = 5.0

var buffers: Array[PackedFloat32Array] = []
var area: Rect2
var lamps: PackedVector3Array = []

var _relief: SurroundingsRelief
var _pieces: Dictionary[Vector2i, PackedFloat32Array] = {}


func _init(relief: SurroundingsRelief) -> void:
	_relief = relief


func collect(areas: Array[OsmExtract.Area], ground: GroundBuilder) -> void:
	var houses: BuildingCollector = BuildingCollector.new(_relief.area)
	houses.collect(areas, ground)
	area = _relief.bounds
	for building: BuildingData in houses.buildings:
		area = area.expand(building.footprint[0])
		if _relief.is_inside(building.footprint[0]):
			continue
		var style: BuildingStyle = BuildingStyle.create(building, 0.4)
		if style.area < _LEAST_AREA or building.kind == WorldTypes.BuildingKind.CANOPY:
			continue
		var is_near: bool = _relief.bounds.grow(OutskirtsBuilder.WIDTH).has_point(building.footprint[0])
		_add_building(building, style, is_near)
	for piece: PackedFloat32Array in _pieces.values():
		buffers.append(piece)


## Im Streifen am Rand steht das Haus schon; dort fehlt nur seine Laterne.
func _add_building(building: BuildingData, style: BuildingStyle, is_near: bool) -> void:
	var axis: Vector2 = _longest_edge(building.footprint)
	var across: Vector2 = Vector2(-axis.y, axis.x)
	var box: Rect2 = Rect2(building.footprint[0].dot(axis), building.footprint[0].dot(across), 0.0, 0.0)
	for corner: Vector2 in building.footprint:
		box = box.expand(Vector2(corner.dot(axis), corner.dot(across)))
	if box.size.y > box.size.x:
		var turned: Vector2 = axis
		axis = across
		across = -turned
		box = Rect2(box.position.y, -box.end.x, box.size.y, box.size.x)
	# Ein verwinkelter Grundriss füllt sein Rechteck nicht aus; der Körper behält seine Fläche.
	var share: float = sqrt(clampf(style.area / box.get_area(), 0.3, 1.0))
	var middle: Vector2 = axis * box.get_center().x + across * box.get_center().y
	var size: Vector2 = box.size * share
	var is_flat: bool = style.shape == WorldTypes.RoofShape.FLAT or minf(size.x, size.y) > 24.0
	var rise: float = 0.0 if is_flat else minf(size.y * 0.5 * style.slope, style.max_rise)
	var wall: Color = _wall_color(style)
	var roof: int = _roof_tone(style, is_flat)
	if not is_near:
		_add_body(middle, axis, size, Vector2(style.eaves, rise), wall, roof)
	if not is_near and building.kind == WorldTypes.BuildingKind.CHURCH and style.area > 180.0:
		var tower: Vector2 = middle - axis * (size.x * 0.5 + 2.0)
		_add_body(tower, axis, Vector2(6.5, 6.5), Vector2(style.eaves * 2.2 + 4.0, -16.0), wall, roof)
	if posmod(building.variation, _LAMP_SHARE) == 0 and building.kind == WorldTypes.BuildingKind.HOUSE:
		var side: Vector2 = middle + across * (size.y * 0.5 + 6.0)
		if _relief.distance_from_world(side) > 0.0:
			lamps.append(Vector3(side.x, _relief.height_at(side) + _LAMP_HEIGHT, side.y))


## [param heights] sind Traufe und First über dem Boden; ein negativer First ist die Spitze eines
## Turms.
func _add_body(
	middle: Vector2, axis: Vector2, size: Vector2, heights: Vector2, wall: Color, roof: int
) -> void:
	var key: Vector2i = Vector2i((middle / SurroundingsForests.PIECE).floor())
	var ground: float = _relief.height_at(middle) - _BASEMENT
	var values: PackedFloat32Array = [
		axis.x, 0.0, -axis.y, middle.x,
		0.0, 1.0, 0.0, ground,
		axis.y, 0.0, axis.x, middle.y,
		wall.r, wall.g, wall.b, roof / 16.0,
		size.x, size.y, heights.x + _BASEMENT, heights.y,
	]
	var piece: PackedFloat32Array = _pieces.get(key, PackedFloat32Array())
	piece.append_array(values)
	_pieces[key] = piece


static func _longest_edge(footprint: PackedVector2Array) -> Vector2:
	var best: Vector2 = Vector2.RIGHT
	var longest: float = 0.0
	for index: int in footprint.size():
		var edge: Vector2 = footprint[index] - footprint[index - 1]
		if edge.length() > longest:
			longest = edge.length()
			best = edge / longest
	return best


## Baustoffe mit eigener Farbe tragen sie sonst in der Textur.
static func _wall_color(style: BuildingStyle) -> Color:
	match style.wall_layer:
		BuildingStyle.Layer.BRICK:
			return Color(0.46, 0.31, 0.25)
		BuildingStyle.Layer.STONE:
			return Color(0.47, 0.44, 0.39)
	return style.wall_color


## Zeile der Dachfarben im Shader: erst die Ziegeltöne, dann Schiefer und Flachdach.
static func _roof_tone(style: BuildingStyle, is_flat: bool) -> int:
	if is_flat:
		return BuildingStyle.TILES.size() + 1
	if style.roof_layer == BuildingStyle.Layer.SLATE:
		return BuildingStyle.TILES.size()
	var best: int = 0
	var least: float = INF
	for index: int in BuildingStyle.TILES.size():
		var tone: Color = BuildingStyle.TILES[index]
		var gap: float = (
			absf(tone.r - style.roof_color.r) + absf(tone.g - style.roof_color.g) + absf(tone.b - style.roof_color.b)
		)
		if gap < least:
			least = gap
			best = index
	return best
