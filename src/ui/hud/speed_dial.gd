class_name SpeedDial
extends Control
## Rundanzeige: Tempo, Fahrstufe, Tempolimit, Lenkung, Pedale und Leuchten.

const EXTENT: Vector2 = Vector2(360.0, 312.0)

const _MIDDLE: Vector2 = Vector2(228.0, 126.0)
const _DISC: float = 126.0
const _RADIUS: float = 109.0
const _FROM: float = PI * 0.75
const _SWEEP: float = PI * 1.5
const _FASTEST: float = 110.0
const _LAMP: float = 34.0
const _LAMP_STEP: float = 41.0
const _OFF: Color = Color(1.0, 1.0, 1.0, 0.2)
## Tempo über dem Limit, ab dem die Anzeige warnt.
const _TOLERANCE: float = 3.0
const _POP_SECONDS: float = 0.5
## So lange nach dem letzten Wischen leuchtet die Leuchte weiter.
const _WIPED_SECONDS: float = 5.0

## Tempolimit in km/h; 0 blendet das Schild aus.
var limit: int = 0:
	set(value):
		if value != limit:
			limit = value
			_pop = 1.0

var _bus: Bus
var _shown_speed: int = 0
var _pop: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = EXTENT
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func setup(bus: Bus) -> void:
	_bus = bus


func _process(delta: float) -> void:
	if _bus == null or not is_visible_in_tree():
		return
	_pop = maxf(_pop - delta / _POP_SECONDS, 0.0)
	# Erst ab einem halben km/h Unterschied wechselt die Ziffer, sonst flackert sie.
	if absf(_bus.speed_kmh() - _shown_speed) > 0.7:
		_shown_speed = roundi(_bus.speed_kmh())
	queue_redraw()


func _is_too_fast() -> bool:
	return limit > 0 and _bus.speed_kmh() > limit + _TOLERANCE


func _draw() -> void:
	if _bus == null:
		return
	draw_circle(_MIDDLE, _DISC, UiStyle.PANEL, true, -1.0, true)
	_draw_scale()
	_draw_digits()
	_draw_steering()
	_draw_gear_and_pedals()
	_draw_limit_sign()
	_draw_indicators()
	_draw_lamps()


func _angle_of(kmh: float) -> float:
	return _FROM + _SWEEP * clampf(kmh / _FASTEST, 0.0, 1.0)


func _draw_scale() -> void:
	const WIDTH: float = 6.0
	var speed: float = _bus.speed_kmh()
	draw_arc(_MIDDLE, _RADIUS, _FROM, _FROM + _SWEEP, 90, Color(1.0, 1.0, 1.0, 0.12), WIDTH, true)
	var allowed: float = minf(speed, limit) if limit > 0 else speed
	if allowed > 0.5:
		draw_arc(_MIDDLE, _RADIUS, _FROM, _angle_of(allowed), 90, UiStyle.TEXT, WIDTH, true)
	if limit <= 0:
		return
	if speed > limit:
		draw_arc(_MIDDLE, _RADIUS, _angle_of(limit), _angle_of(speed), 40, UiStyle.BAD, WIDTH, true)
	var way: Vector2 = Vector2.from_angle(_angle_of(limit))
	draw_line(_MIDDLE + way * (_RADIUS - 9.0), _MIDDLE + way * (_RADIUS + 6.0), UiStyle.BAD, 3.0, true)


func _draw_digits() -> void:
	const LETTERS: int = 74
	var top: float = _MIDDLE.y - UiStyle.height_of(LETTERS) * 0.5 - 16.0
	UiStyle.write(
		self, str(_shown_speed), Vector2(_MIDDLE.x - 90.0, top), 180.0, LETTERS,
		UiStyle.BAD if _is_too_fast() else UiStyle.TEXT, UiStyle.Weight.LIGHT, HORIZONTAL_ALIGNMENT_CENTER
	)
	UiStyle.write(
		self, "km/h", Vector2(_MIDDLE.x - 60.0, _MIDDLE.y + 22.0), 120.0, 15, UiStyle.TEXT_MUTED,
		UiStyle.Weight.REGULAR, HORIZONTAL_ALIGNMENT_CENTER
	)


## Stellung des Lenkrads, von außen sonst nicht zu sehen.
func _draw_steering() -> void:
	const HALF: float = 50.0
	var y: float = _MIDDLE.y + 58.0
	var steer: float = _bus.controls.steering
	var middle: Vector2 = Vector2(_MIDDLE.x, y)
	draw_line(middle - Vector2(HALF, 0.0), middle + Vector2(HALF, 0.0), Color(1.0, 1.0, 1.0, 0.18), 3.0, true)
	draw_line(middle, middle + Vector2(HALF * steer, 0.0), Color(1.0, 1.0, 1.0, 0.6), 3.0, true)
	draw_circle(middle + Vector2(HALF * steer, 0.0), 5.0, UiStyle.TEXT, true, -1.0, true)


func _draw_gear_and_pedals() -> void:
	const NEAR: float = 26.0
	const LENGTH: float = 40.0
	var middle: Vector2 = _MIDDLE + Vector2(0.0, 92.0)
	var letters: int = 26
	UiStyle.write(
		self, _bus.powertrain.gear_label(), middle - Vector2(40.0, UiStyle.height_of(letters) * 0.5), 80.0,
		letters, UiStyle.ACCENT, UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		var from: Vector2 = middle + Vector2(side * NEAR, 0.0)
		var share: float = _bus.controls.brake if side < 0.0 else _bus.controls.throttle
		draw_line(from, from + Vector2(side * LENGTH, 0.0), Color(1.0, 1.0, 1.0, 0.15), 4.0, true)
		if share > 0.01:
			var color: Color = UiStyle.BAD if side < 0.0 else UiStyle.GOOD
			draw_line(from, from + Vector2(side * LENGTH * share, 0.0), color, 4.0, true)


## Verkehrszeichen für das Tempolimit; ein neues Limit springt kurz ins Auge.
func _draw_limit_sign() -> void:
	if limit <= 0:
		return
	var middle: Vector2 = Vector2(44.0, _MIDDLE.y + 4.0)
	var radius: float = 35.0 * (1.0 + 0.22 * _pop * _pop)
	draw_circle(middle, radius + 1.5, Color(0.0, 0.0, 0.0, 0.35), true, -1.0, true)
	draw_circle(middle, radius, Color.WHITE, true, -1.0, true)
	draw_arc(middle, radius * 0.86, 0.0, TAU, 60, Color(0.8, 0.05, 0.08), radius * 0.2, true)
	var letters: int = roundi(radius * (0.86 if limit < 100 else 0.64))
	UiStyle.write(
		self, str(limit), middle - Vector2(radius, UiStyle.height_of(letters) * 0.5), radius * 2.0, letters,
		Color(0.05, 0.05, 0.06), UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
	)


func _draw_indicators() -> void:
	const ARROW: PackedVector2Array = [
		Vector2(-10.0, 0.0), Vector2(0.0, -10.0), Vector2(0.0, -4.5), Vector2(10.0, -4.5), Vector2(10.0, 4.5),
		Vector2(0.0, 4.5), Vector2(0.0, 10.0),
	]
	for side: float in [-1.0, 1.0] as Array[float]:
		var is_lit: bool = _bus.equipment.is_left_lit() if side < 0.0 else _bus.equipment.is_right_lit()
		var middle: Vector2 = _MIDDLE + Vector2(side * 106.0, -100.0)
		draw_circle(middle, 20.0, UiStyle.PANEL, true, -1.0, true)
		var arrow: PackedVector2Array = Transform2D(0.0, Vector2(-side, 1.0), 0.0, middle) * ARROW
		draw_colored_polygon(arrow, Color(0.35, 0.95, 0.45) if is_lit else _OFF)


func _draw_lamps() -> void:
	const COUNT: int = 7
	var width: float = COUNT * _LAMP_STEP + 14.0
	var area: Rect2 = Rect2(EXTENT.x - width, EXTENT.y - 46.0, width, 46.0)
	draw_style_box(UiStyle.flat(UiStyle.PANEL, 23), area)
	var equipment: BusEquipment = _bus.equipment
	var place: Vector2 = area.position + Vector2(7.0 + (_LAMP_STEP - _LAMP) * 0.5, 6.0)
	for lamp: Array in [
		[SymbolSheet.Symbol.PARKING, _bus.controls.parking_brake, UiStyle.BAD],
		[SymbolSheet.Symbol.STOP_BRAKE, _bus.is_held_at_stop, UiStyle.ACCENT],
		[SymbolSheet.Symbol.DOORS, not equipment.are_doors_closed(), UiStyle.BAD],
		[SymbolSheet.Symbol.KNEEL, equipment.kneel > 0.0, UiStyle.ACCENT],
		[SymbolSheet.Symbol.LOW_BEAM, equipment.low_beam, UiStyle.GOOD],
		[SymbolSheet.Symbol.CABIN_LIGHT, equipment.cabin_light, UiStyle.TEXT],
		[SymbolSheet.Symbol.WIPER, equipment.wipers.parked_seconds < _WIPED_SECONDS, UiStyle.GOOD],
	] as Array[Array]:
		var symbol: SymbolSheet.Symbol = lamp[0]
		var is_lit: bool = lamp[1]
		var color: Color = lamp[2]
		draw_texture_rect_region(
			SymbolSheet.texture(), Rect2(place, Vector2.ONE * _LAMP), SymbolSheet.cell(symbol),
			color.lightened(0.2) if is_lit else _OFF
		)
		place.x += _LAMP_STEP
