class_name MiniMap
extends Control
## Karte unten links. Auf Tastendruck wächst sie zur Übersicht mit der ganzen Linie.

const _SMALL: Vector2 = Vector2(330.0, 300.0)
const _LARGE: Vector2 = Vector2(1240.0, 700.0)
## So weit rückt die Übersicht nach oben, damit die Rundanzeige frei bleibt.
const _RISE: float = 50.0
const _GROW_SECONDS: float = 0.35
## Bildpunkte je Meter im Stand und ab [constant _FAST] km/h.
const _NEAR_ZOOM: float = 1.5
const _FAR_ZOOM: float = 0.62
const _FAST: float = 75.0
## Bereich der Übersicht ohne Linie.
const _FREE_AREA: Vector2 = Vector2(3600.0, 2100.0)

var is_large: bool = false
## Straßenname unter der Karte.
var street: String = ""

var _bus: Bus
var _service: LineService
var _view: MapView = MapView.new()
var _rim: DrawLayer = DrawLayer.create(_draw_rim)
var _north: DrawLayer = DrawLayer.create(_draw_north)
var _plate: DrawLayer = DrawLayer.create(_draw_street)
## Bereich der ganzen Linie.
var _route_area: Rect2
var _share: float = 0.0
var _zoom: float = _NEAR_ZOOM
var _turn: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_view.has_bus = true
	add_child(_view)
	for layer: DrawLayer in [_rim, _north, _plate] as Array[DrawLayer]:
		_view.add_child(layer)
	_rim.set_anchors_preset(Control.PRESET_FULL_RECT)


func setup(bus: Bus) -> void:
	_bus = bus


func show_service(service: LineService) -> void:
	_service = service
	if service == null:
		_view.show_route(null, UiStyle.ACCENT)
		_view.next_stop = -1
		var stops: Array[LineStop] = []
		for point: GameSession.StartPoint in GameSession.start_points():
			stops.append(point.stop)
		_view.show_stops(stops)
	else:
		_view.show_route(service.route, UiStyle.line_color(service.route.line))
		_route_area = MapView.area_of(service.route)


func _process(delta: float) -> void:
	if _bus == null or not is_visible_in_tree():
		return
	_share = move_toward(_share, 1.0 if is_large else 0.0, delta / _GROW_SECONDS)
	var grown: float = smoothstep(0.0, 1.0, _share)
	var frame: Transform3D = _bus.sections[0].get_global_transform_interpolated()
	var heading: Vector2 = -Vector2(frame.basis.z.x, frame.basis.z.z).normalized()
	_view.bus_place = Vector2(frame.origin.x, frame.origin.z)
	_view.bus_heading = heading
	var is_north_up: bool = Settings.get_bool(SettingKeys.MAP_NORTH_UP)
	var speed: float = clampf(_bus.speed_kmh() / _FAST, 0.0, 1.0)
	_zoom = lerpf(_zoom, lerpf(_NEAR_ZOOM, _FAR_ZOOM, speed), 1.0 - exp(-1.2 * delta))
	_turn = lerp_angle(_turn, 0.0 if is_north_up else -Vector2.UP.angle_to(heading), 1.0 - exp(-6.0 * delta))
	_place(grown)
	var overview: Rect2 = _overview()
	var whole: float = minf((_LARGE.x - 150.0) / overview.size.x, (_LARGE.y - 110.0) / overview.size.y)
	_view.focus = _view.bus_place.lerp(overview.get_center(), grown)
	_view.zoom = _zoom * pow(whole / _zoom, grown)
	_view.turn = lerp_angle(_turn, 0.0, grown)
	_view.anchor = Vector2(0.5, 0.5 if is_north_up else lerpf(0.68, 0.5, grown))
	_view.shows_names = _share > 0.98
	if _service != null:
		_view.next_stop = _service.next
		_view.set_passed(_service.progress)
	_view.refresh()
	_north.position = _north_place()
	_rim.show_state([_view.size])
	_plate.visible = not street.is_empty() and not is_large
	_plate.show_state([street, _view.size])


## Das Fenster wächst von seiner Ecke zur Bildmitte.
func _place(grown: float) -> void:
	var from: Vector2 = Vector2(UiStyle.EDGE, size.y - UiStyle.EDGE - _SMALL.y)
	var target: Vector2 = Vector2(minf(_LARGE.x, size.x - 80.0), minf(_LARGE.y, size.y - 80.0))
	_view.position = from.lerp((size - target) * 0.5 - Vector2(0.0, _RISE), grown)
	_view.size = _SMALL.lerp(target, grown)


func _overview() -> Rect2:
	if _service == null:
		return Rect2(_view.bus_place - _FREE_AREA * 0.5, _FREE_AREA)
	return _route_area


func _draw_rim(layer: DrawLayer) -> void:
	var rim: StyleBoxFlat = UiStyle.flat(Color.TRANSPARENT, roundi(_view.corner))
	rim.draw_center = false
	rim.border_color = Color(1.0, 1.0, 1.0, 0.16)
	rim.set_border_width_all(1)
	layer.draw_style_box(rim, Rect2(Vector2.ZERO, layer.size))


## Stelle am Kartenrand, die nach Norden zeigt.
func _north_place() -> Vector2:
	const INSET: float = 18.0
	var half: Vector2 = _view.size * 0.5 - Vector2.ONE * INSET
	var way: Vector2 = Vector2.UP.rotated(_view.turn)
	return _view.size * 0.5 + way * minf(
		half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001)
	)


static func _draw_north(layer: DrawLayer) -> void:
	layer.draw_circle(Vector2.ZERO, 12.0, Color(UiStyle.BACKGROUND, 0.75), true, -1.0, true)
	UiStyle.write(
		layer, "N", Vector2(-12.0, UiStyle.height_of(14) * -0.5), 24.0, 14, UiStyle.TEXT_MUTED,
		UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
	)


func _draw_street(layer: DrawLayer) -> void:
	const LETTERS: int = 16
	const HEIGHT: float = 32.0
	var width: float = minf(UiStyle.width_of(street, LETTERS) + 28.0, _view.size.x - 16.0)
	var area: Rect2 = Rect2(8.0, _view.size.y - HEIGHT - 8.0, width, HEIGHT)
	layer.draw_style_box(UiStyle.flat(Color(UiStyle.BACKGROUND, 0.85), 8), area)
	UiStyle.write(
		layer, street, area.position + Vector2(14.0, (HEIGHT - UiStyle.height_of(LETTERS)) * 0.5),
		width - 26.0, LETTERS
	)
