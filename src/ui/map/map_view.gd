class_name MapView
extends Control
## Kartenausschnitt mit Linienweg, Haltestellen und Bus.

const _GROUND: Shader = preload("res://src/ui/map/map_ground.gdshader")
const _FILL: Shader = preload("res://src/ui/map/map_fill.gdshader")
const _LINE: Shader = preload("res://src/ui/map/map_line.gdshader")
const _STOP: Shader = preload("res://src/ui/map/map_stop.gdshader")
const _GROUND_COLORS: Dictionary[WorldTypes.Ground, Color] = {
	WorldTypes.Ground.MEADOW: Color(0.102, 0.124, 0.122),
	WorldTypes.Ground.LAWN: Color(0.108, 0.13, 0.128),
	WorldTypes.Ground.FIELD_CROP: Color(0.118, 0.13, 0.122),
	WorldTypes.Ground.FIELD_SOIL: Color(0.118, 0.13, 0.122),
	WorldTypes.Ground.FIELD_STUBBLE: Color(0.118, 0.13, 0.122),
	WorldTypes.Ground.FOREST: Color(0.07, 0.112, 0.1),
	WorldTypes.Ground.GRAVEL: Color(0.13, 0.14, 0.152),
	WorldTypes.Ground.PAVED: Color(0.14, 0.15, 0.168),
	WorldTypes.Ground.ROCK: Color(0.12, 0.128, 0.135),
	WorldTypes.Ground.WATER: Color(0.1, 0.19, 0.28),
	WorldTypes.Ground.SCRUB: Color(0.082, 0.118, 0.108),
}
const _BUILDING: Color = Color(0.225, 0.245, 0.28)
const _WALL: Color = Color(0.27, 0.293, 0.332)
const _CASING: Color = Color(0.055, 0.065, 0.078)
const _STREAM: Color = Color(0.16, 0.3, 0.42)
## Straßenfarben und halbe Mindestbreiten in Bildpunkten, von der Autobahn bis zur Treppe.
const _ROADS: PackedColorArray = [
	Color(0.66, 0.6, 0.45), Color(0.6, 0.56, 0.45), Color(0.62, 0.64, 0.67), Color(0.52, 0.55, 0.59),
	Color(0.4, 0.43, 0.475), Color(0.4, 0.43, 0.475), Color(0.33, 0.355, 0.395), Color(0.24, 0.27, 0.27),
	Color(0.24, 0.27, 0.27), Color(0.24, 0.27, 0.27),
]
const _ROAD_WIDTHS: PackedFloat32Array = [1.3, 0.8, 0.95, 0.75, 0.35, 0.35, 0.2, 0.15, 0.1, 0.1]
const _ROUTE_WIDTH: float = 2.6

## Weltpunkt am Ankerpunkt des Fensters und Drehung; 0 zeigt nach Norden.
var focus: Vector2
var anchor: Vector2 = Vector2(0.5, 0.5)
var turn: float = 0.0
## Bildpunkte je Meter.
var zoom: float = 1.0
var corner: float = 14.0
var route: LineRoute
var route_color: Color = UiStyle.ACCENT
## Gezeigte Haltestellen, siehe [method show_stops], und die Nummer der hervorgehobenen.
var stops: Array[LineStop] = []
var next_stop: int = -1:
	set(value):
		if value != next_stop:
			next_stop = value
			_stop_material.set_shader_parameter(&"next", value)
var shows_names: bool = false
var has_bus: bool = false
var bus_place: Vector2
var bus_heading: Vector2 = Vector2.UP

var _plane: Node2D = Node2D.new()
var _marks: MapMarks = MapMarks.new(self)
var _bus: DrawLayer = DrawLayer.create(_draw_bus)
var _materials: Array[ShaderMaterial] = []
var _stop_node: MeshInstance2D
var _stop_material: ShaderMaterial = ShaderMaterial.new()
var _route_node: MeshInstance2D
var _route_material: ShaderMaterial
var _details: Array[MeshInstance2D] = []
var _window: Rect2
var _passed: float = -INF


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_notify_transform(true)
	add_child(_plane)
	add_child(_marks)
	add_child(_bus)


func _ready() -> void:
	var map: MapData = MapData.shared()
	_add_ground(map)
	_add_layer(map.lines, _line_material(_ROADS, _ROAD_WIDTHS, 1.0, _CASING))
	_add_layer(map.lines, _line_material(_ROADS, _ROAD_WIDTHS, 0.0))
	var fill: ShaderMaterial = _material(_FILL)
	fill.set_shader_parameter(&"tint", _BUILDING)
	_add_layer(map.buildings, fill)
	_details = [_add_layer(map.walls, _line_material(_ROADS, _ROAD_WIDTHS, 0.0))]
	_route_material = _line_material(_ROADS, _ROAD_WIDTHS, 0.0)
	_route_node = _add_layer(null, _route_material)
	_stop_material.shader = _STOP
	_stop_material.set_shader_parameter(&"rim_color", UiStyle.BACKGROUND)
	_materials.append(_stop_material)
	_stop_node = _add_layer(null, _stop_material)
	_show_route()
	_show_stops()
	resized.connect(refresh)
	refresh()


## Mit einem hereingleitenden Menü wandert auch das Fenster.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
		_place_window()


func _material(shader: Shader) -> ShaderMaterial:
	var material_in: ShaderMaterial = ShaderMaterial.new()
	material_in.shader = shader
	_materials.append(material_in)
	return material_in


func _line_material(
	colors: PackedColorArray, widths: PackedFloat32Array, casing: float, cover: Color = Color.TRANSPARENT
) -> ShaderMaterial:
	var material_in: ShaderMaterial = _material(_LINE)
	var tints: PackedColorArray = colors + PackedColorArray([_STREAM, _WALL])
	if cover.a > 0.0:
		tints.fill(cover)
	material_in.set_shader_parameter(&"colors", tints)
	material_in.set_shader_parameter(&"least", widths + PackedFloat32Array([0.5, 0.35]))
	material_in.set_shader_parameter(&"casing", casing)
	return material_in


func _add_layer(mesh: Mesh, material_in: ShaderMaterial) -> MeshInstance2D:
	var node: MeshInstance2D = MeshInstance2D.new()
	node.mesh = mesh
	node.material = material_in
	_plane.add_child(node)
	return node


func _add_ground(map: MapData) -> void:
	# Die Rasterpunkte liegen in der Mitte ihrer Bildpunkte.
	var extent: Vector2 = map.bounds.size * (Vector2.ONE + Vector2.ONE / (Vector2(map.ground.get_size()) - Vector2.ONE))
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(extent.x, -extent.y)
	var material_in: ShaderMaterial = _material(_GROUND)
	var colors: PackedColorArray = []
	for kind: int in WorldTypes.Ground.size():
		colors.append(_GROUND_COLORS[kind as WorldTypes.Ground])
	material_in.set_shader_parameter(&"colors", colors)
	material_in.set_shader_parameter(&"kinds", map.ground_texture())
	_add_layer(quad, material_in).position = map.bounds.get_center()


## Außerhalb der Karte geht das Grünland einfach weiter.
func _draw() -> void:
	draw_style_box(
		UiStyle.flat(_GROUND_COLORS[WorldTypes.Ground.MEADOW], roundi(corner)), Rect2(Vector2.ZERO, size)
	)


## Hebt den Weg einer Linie hervor.
func show_route(p_route: LineRoute, color: Color) -> void:
	route = p_route
	route_color = color
	if is_node_ready():
		_show_route()
	if route != null:
		show_stops(route.stops)


func show_stops(p_stops: Array[LineStop]) -> void:
	stops = p_stops
	if is_node_ready():
		_show_stops()


## Ein Quadrat je Haltestelle; Größe und Farbe bestimmt der Shader.
func _show_stops() -> void:
	const CORNERS: PackedVector2Array = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	_stop_node.visible = not stops.is_empty()
	if stops.is_empty():
		return
	var places: PackedVector2Array = []
	var corners: PackedVector2Array = []
	var details: PackedFloat32Array = []
	var indices: PackedInt32Array = []
	for index: int in stops.size():
		var is_end: bool = route != null and (index == 0 or index == stops.size() - 1)
		var first: int = places.size()
		for way: Vector2 in CORNERS:
			places.append(Vector2(stops[index].kerb.x, stops[index].kerb.z))
			corners.append(way)
			details.append_array([index, 1.0 if is_end else 0.0, 0.0, 0.0])
		for corner_index: int in [0, 1, 2, 0, 2, 3] as Array[int]:
			indices.append(first + corner_index)
	_stop_node.mesh = LineMesh.create_flat(places, corners, details, indices)
	_stop_material.set_shader_parameter(&"tint", route_color)


func _show_route() -> void:
	_route_node.visible = route != null
	if route == null:
		return
	var points: PackedVector2Array = []
	for point: Vector3 in route.path:
		points.append(Vector2(point.x, point.z))
	var mesh: LineMesh = LineMesh.new()
	mesh.add(points, 0.0, 0)
	_route_node.mesh = mesh.create()
	_route_material.set_shader_parameter(&"colors", PackedColorArray([route_color]))
	_route_material.set_shader_parameter(&"least", PackedFloat32Array([_ROUTE_WIDTH]))
	_route_material.set_shader_parameter(&"passed_color", route_color.lerp(_CASING, 0.62))
	_passed = -INF
	set_passed(-1.0)


## Der bereits gefahrene Teil der Linie verblasst, meterweise: Jeder geänderte Wert schickt alle
## Angaben des Materials neu zur Grafikkarte.
func set_passed(distance: float) -> void:
	if absf(distance - _passed) >= 1.0:
		_passed = distance
		_route_material.set_shader_parameter(&"passed", distance)


## Zeigt einen Bereich der Welt mit [param margin] Bildpunkten Rand.
func fit(area: Rect2, margin: float) -> void:
	if minf(size.x, size.y) <= margin * 2.0:
		return
	focus = area.get_center()
	turn = 0.0
	zoom = minf(
		(size.x - margin * 2.0) / maxf(area.size.x, 1.0), (size.y - margin * 2.0) / maxf(area.size.y, 1.0)
	)
	refresh()


static func area_of(p_route: LineRoute) -> Rect2:
	var area: Rect2 = Rect2(p_route.path[0].x, p_route.path[0].z, 0.0, 0.0)
	for point: Vector3 in p_route.path:
		area = area.expand(Vector2(point.x, point.z))
	return area


## Überträgt Ausschnitt, Drehung und Maßstab auf die Ebenen.
func refresh() -> void:
	const DETAILED: float = 0.35
	_plane.transform = Transform2D(turn, Vector2.ONE * zoom, 0.0, size * anchor) * Transform2D(0.0, -focus)
	_marks.show_state([_plane.transform, next_stop, stops, size] if shows_names else [])
	_bus.visible = has_bus
	_bus.position = to_view(bus_place)
	_bus.rotation = Vector2.UP.angle_to(bus_heading) + turn
	for node: MeshInstance2D in _details:
		node.visible = zoom > DETAILED
	_place_window()


## Die Shader schneiden die Karte auf das abgerundete Fenster zu.
func _place_window() -> void:
	var area: Rect2 = get_global_rect()
	if area == _window:
		return
	_window = area
	var middle: Vector2 = _window.get_center()
	var stretch: float = get_global_transform().get_scale().x
	for material_in: ShaderMaterial in _materials:
		material_in.set_shader_parameter(
			&"window", Vector4(middle.x, middle.y, _window.size.x * 0.5, _window.size.y * 0.5)
		)
		material_in.set_shader_parameter(&"corner", corner * stretch)
		material_in.set_shader_parameter(&"stretch", stretch)


## Stelle eines Weltpunkts in dieser Ansicht.
func to_view(place: Vector2) -> Vector2:
	return _plane.transform * place


## Pfeil in Fahrtrichtung.
static func _draw_bus(layer: DrawLayer) -> void:
	var arrow: PackedVector2Array = [
		Vector2(0.0, -13.0), Vector2(9.0, 10.0), Vector2(0.0, 5.5), Vector2(-9.0, 10.0),
	]
	layer.draw_colored_polygon(arrow, Color.WHITE)
	arrow.append(arrow[0])
	arrow.append(arrow[1])
	layer.draw_polyline(arrow, UiStyle.BACKGROUND, 2.5, true)
