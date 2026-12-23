extends Node2D
## Zeichnet die importierte Welt als Kontrollkarten nach [code]user://screenshots[/code].
##
## Aufruf: [code]godot --path . res://tools/world_import/map_preview.tscn[/code]

const _GROUND_COLORS: PackedColorArray = [
	Color("8fae62"), Color("a3bd7a"), Color("c4bd6e"), Color("9a7a58"), Color("d3bf86"),
	Color("4d7040"), Color("aaa79f"), Color("8d8d8d"), Color("a08c78"), Color("5d86b0"),
]
const _ROAD_COLORS: PackedColorArray = [
	Color("d0566a"), Color("e0899a"), Color("f2b04a"), Color("f5e07a"), Color("ffffff"),
	Color("e6e6f2"), Color("dcdcdc"), Color("7c5f3c"), Color("b04a30"), Color("ff30ff"),
]
const _VIEWS: Array[Dictionary] = [
	{"name": "map_world", "center": Vector2(0, 0), "scale": 0.17},
	{"name": "map_ochtendung", "center": Vector2(-2500, 560), "scale": 1.6},
	{"name": "map_ochtendung_detail", "center": Vector2(-2480, 520), "scale": 7.0},
	{"name": "map_bassenheim_detail", "center": Vector2(2540, -660), "scale": 7.0},
	{"name": "map_interchange", "center": Vector2(3700, -500), "scale": 1.0},
]

var _world: WorldData
var _ground: ImageTexture


func _ready() -> void:
	_world = load(WorldData.PATH)
	_ground = ImageTexture.create_from_image(_shade_ground())
	for view: Dictionary in _VIEWS:
		var factor: float = view["scale"]
		var center: Vector2 = view["center"]
		scale = Vector2(factor, factor)
		position = get_viewport_rect().size * 0.5 - center * factor
		queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		var file_name: String = view["name"]
		await Screenshot.capture(get_viewport(), file_name)
	get_tree().quit()


func _shade_ground() -> Image:
	var size: Vector2i = _world.grid_size
	var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8)
	for y: int in size.y:
		for x: int in size.x:
			var kind: int = _world.ground[y * size.x + x] & ~WorldData.OCCUPIED_BIT
			var slope: float = _world.height_at_cell(x + 1, y + 1) - _world.height_at_cell(x - 1, y - 1)
			var light: float = clampf(0.92 + slope * 0.22, 0.35, 1.3)
			var color: Color = _GROUND_COLORS[kind]
			image.set_pixel(x, y, Color(color.r * light, color.g * light, color.b * light))
	return image


func _draw() -> void:
	draw_texture_rect(_ground, _world.bounds(), false)
	for road: RoadSegment in _world.roads:
		var line: PackedVector2Array = _flatten(road.points)
		if road.sidewalk_left + road.sidewalk_right > 0.0:
			draw_polyline(line, Color(0.5, 0.5, 0.55), road.width + road.sidewalk_left + road.sidewalk_right)
		draw_polyline(line, _ROAD_COLORS[road.road_class], road.width)
		if road.bridge:
			draw_polyline(line, Color.BLACK, road.width * 0.3)
	for junction: RoadJunction in _world.junctions:
		var outline: PackedVector2Array = _flatten(junction.outline)
		outline.append(outline[0])
		draw_polyline(outline, Color(0.1, 0.4, 1.0), 0.25)
	for building: BuildingData in _world.buildings:
		if not Geometry2D.triangulate_polygon(building.footprint).is_empty():
			draw_colored_polygon(building.footprint, Color(0.45, 0.28, 0.25))
	for stop: BusStop in _world.bus_stops:
		var at: Vector2 = Vector2(stop.position.x, stop.position.z)
		draw_circle(at, 1.6, Color(0.0, 0.6, 0.2))
		draw_line(at, at + stop.facing * 4.0, Color(0.0, 0.6, 0.2), 0.6)
	for point: WorldPoint in _world.points:
		var at: Vector2 = Vector2(point.position.x, point.position.z)
		match point.kind:
			WorldTypes.PointKind.LAMP: draw_circle(at, 0.5, Color.YELLOW)
			WorldTypes.PointKind.TREE: draw_circle(at, 1.8, Color(0.1, 0.35, 0.1))
			WorldTypes.PointKind.GIVE_WAY: draw_circle(at, 0.7, Color.RED)
			WorldTypes.PointKind.CITY_LIMIT: draw_circle(at, 2.5, Color.ORANGE)


static func _flatten(points: PackedVector3Array) -> PackedVector2Array:
	var line: PackedVector2Array = []
	for point: Vector3 in points:
		line.append(Vector2(point.x, point.z))
	return line
