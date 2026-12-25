class_name SpeedDial
extends Control
## Rundanzeige: Tempo, Fahrstufe, Tempolimit, Lenkung, Pedale und Leuchten. Jedes Teil ist eine
## eigene Ebene, die sich nur bei sichtbaren Änderungen neu zeichnet.

const EXTENT: Vector2 = Vector2(360.0, 312.0)

const _MIDDLE: Vector2 = Vector2(228.0, 126.0)
const _DISC: float = 126.0
const _RADIUS: float = 109.0
const _SCALE_WIDTH: float = 6.0
const _FROM: float = PI * 0.75
const _SWEEP: float = PI * 1.5
const _FASTEST: float = 110.0
## Halbe Länge der Lenkanzeige und Länge einer Pedalanzeige.
const _STEER_HALF: float = 50.0
const _PEDAL: float = 40.0
## Stufen je Bildpunkt, in denen sich Zeiger und Balken bewegen.
const _FINENESS: float = 2.0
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
var _scale_layer: DrawLayer = DrawLayer.create(_draw_scale)
var _digits_layer: DrawLayer = DrawLayer.create(_draw_digits)
var _steering_layer: DrawLayer = DrawLayer.create(_draw_steering)
var _pedal_layer: DrawLayer = DrawLayer.create(_draw_gear_and_pedals)
var _limit_layer: DrawLayer = DrawLayer.create(_draw_limit_sign)
var _arrow_layer: DrawLayer = DrawLayer.create(_draw_indicators)
var _lamp_layer: DrawLayer = DrawLayer.create(_draw_lamps)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = EXTENT
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for layer: DrawLayer in [
		_scale_layer, _digits_layer, _steering_layer, _pedal_layer, _limit_layer, _arrow_layer, _lamp_layer,
	] as Array[DrawLayer]:
		layer.visible = false
		add_child(layer)


func setup(bus: Bus) -> void:
	_bus = bus
	for layer: DrawLayer in get_children():
		layer.visible = true


func _process(delta: float) -> void:
	if _bus == null or not is_visible_in_tree():
		return
	_pop = maxf(_pop - delta / _POP_SECONDS, 0.0)
	# Erst ab einem halben km/h Unterschied wechselt die Ziffer, sonst flackert sie.
	if absf(_bus.speed_kmh() - _shown_speed) > 0.7:
		_shown_speed = roundi(_bus.speed_kmh())
	_show_states()


## Nennt jeder Ebene, was sie zeigt, stetige Werte in kleinen Schritten.
func _show_states() -> void:
	var equipment: BusEquipment = _bus.equipment
	_scale_layer.show_state([_steps(_bus.speed_kmh() * _SWEEP * _RADIUS / _FASTEST), limit])
	_digits_layer.show_state([_shown_speed, _is_too_fast()])
	_steering_layer.show_state([_steps(_bus.steering.share(_bus.speed) * _STEER_HALF)])
	_pedal_layer.show_state([
		_bus.powertrain.gear_label(), _steps(_bus.controls.brake * _PEDAL), _steps(_bus.controls.throttle * _PEDAL),
	])
	_limit_layer.show_state([limit, _pop])
	_arrow_layer.show_state([equipment.is_left_lit(), equipment.is_right_lit()])
	_lamp_layer.show_state(_lamps().map(func(lamp: Array) -> bool: return lamp[1]))


static func _steps(pixels: float) -> int:
	return roundi(pixels * _FINENESS)


func _is_too_fast() -> bool:
	return limit > 0 and _bus.speed_kmh() > limit + _TOLERANCE


## Alles Unveränderliche.
func _draw() -> void:
	if _bus == null:
		return
	draw_circle(_MIDDLE, _DISC, UiStyle.PANEL, true, -1.0, true)
	draw_arc(_MIDDLE, _RADIUS, _FROM, _FROM + _SWEEP, 90, Color(1.0, 1.0, 1.0, 0.12), _SCALE_WIDTH, true)
	UiStyle.write(
		self, "km/h", Vector2(_MIDDLE.x - 60.0, _MIDDLE.y + 22.0), 120.0, 15, UiStyle.TEXT_MUTED,
		UiStyle.Weight.REGULAR, HORIZONTAL_ALIGNMENT_CENTER
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		draw_circle(_arrow_place(side), 20.0, UiStyle.PANEL, true, -1.0, true)
	draw_style_box(UiStyle.flat(UiStyle.PANEL, 23), _lamp_area())


func _angle_of(kmh: float) -> float:
	return _FROM + _SWEEP * clampf(kmh / _FASTEST, 0.0, 1.0)


func _draw_scale(layer: DrawLayer) -> void:
	var speed: float = _bus.speed_kmh()
	var allowed: float = minf(speed, limit) if limit > 0 else speed
	if allowed > 0.5:
		layer.draw_arc(_MIDDLE, _RADIUS, _FROM, _angle_of(allowed), 90, UiStyle.TEXT, _SCALE_WIDTH, true)
	if limit <= 0:
		return
	if speed > limit:
		layer.draw_arc(_MIDDLE, _RADIUS, _angle_of(limit), _angle_of(speed), 40, UiStyle.BAD, _SCALE_WIDTH, true)
	var way: Vector2 = Vector2.from_angle(_angle_of(limit))
	layer.draw_line(_MIDDLE + way * (_RADIUS - 9.0), _MIDDLE + way * (_RADIUS + 6.0), UiStyle.BAD, 3.0, true)


func _draw_digits(layer: DrawLayer) -> void:
	const LETTERS: int = 74
	var top: float = _MIDDLE.y - UiStyle.height_of(LETTERS) * 0.5 - 16.0
	UiStyle.write(
		layer, str(_shown_speed), Vector2(_MIDDLE.x - 90.0, top), 180.0, LETTERS,
		UiStyle.BAD if _is_too_fast() else UiStyle.TEXT, UiStyle.Weight.LIGHT, HORIZONTAL_ALIGNMENT_CENTER
	)


## Stellung des Lenkrads, von außen sonst nicht zu sehen.
func _draw_steering(layer: DrawLayer) -> void:
	var middle: Vector2 = Vector2(_MIDDLE.x, _MIDDLE.y + 58.0)
	var half: Vector2 = Vector2(_STEER_HALF, 0.0)
	var knob: Vector2 = middle + half * _bus.steering.share(_bus.speed)
	layer.draw_line(middle - half, middle + half, Color(1.0, 1.0, 1.0, 0.18), 3.0, true)
	layer.draw_line(middle, knob, Color(1.0, 1.0, 1.0, 0.6), 3.0, true)
	layer.draw_circle(knob, 5.0, UiStyle.TEXT, true, -1.0, true)


func _draw_gear_and_pedals(layer: DrawLayer) -> void:
	const NEAR: float = 26.0
	var middle: Vector2 = _MIDDLE + Vector2(0.0, 92.0)
	var letters: int = 26
	UiStyle.write(
		layer, _bus.powertrain.gear_label(), middle - Vector2(40.0, UiStyle.height_of(letters) * 0.5), 80.0,
		letters, UiStyle.ACCENT, UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		var from: Vector2 = middle + Vector2(side * NEAR, 0.0)
		var share: float = _bus.controls.brake if side < 0.0 else _bus.controls.throttle
		layer.draw_line(from, from + Vector2(side * _PEDAL, 0.0), Color(1.0, 1.0, 1.0, 0.15), 4.0, true)
		if share > 0.01:
			var color: Color = UiStyle.BAD if side < 0.0 else UiStyle.GOOD
			layer.draw_line(from, from + Vector2(side * _PEDAL * share, 0.0), color, 4.0, true)


## Verkehrszeichen für das Tempolimit; ein neues Limit springt kurz ins Auge.
func _draw_limit_sign(layer: DrawLayer) -> void:
	if limit <= 0:
		return
	var middle: Vector2 = Vector2(44.0, _MIDDLE.y + 4.0)
	var radius: float = 35.0 * (1.0 + 0.22 * _pop * _pop)
	layer.draw_circle(middle, radius + 1.5, Color(0.0, 0.0, 0.0, 0.35), true, -1.0, true)
	layer.draw_circle(middle, radius, Color.WHITE, true, -1.0, true)
	layer.draw_arc(middle, radius * 0.86, 0.0, TAU, 60, Color(0.8, 0.05, 0.08), radius * 0.2, true)
	var letters: int = roundi(radius * (0.86 if limit < 100 else 0.64))
	UiStyle.write(
		layer, str(limit), middle - Vector2(radius, UiStyle.height_of(letters) * 0.5), radius * 2.0, letters,
		Color(0.05, 0.05, 0.06), UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
	)


static func _arrow_place(side: float) -> Vector2:
	return _MIDDLE + Vector2(side * 106.0, -100.0)


func _draw_indicators(layer: DrawLayer) -> void:
	const ARROW: PackedVector2Array = [
		Vector2(-10.0, 0.0), Vector2(0.0, -10.0), Vector2(0.0, -4.5), Vector2(10.0, -4.5), Vector2(10.0, 4.5),
		Vector2(0.0, 4.5), Vector2(0.0, 10.0),
	]
	for side: float in [-1.0, 1.0] as Array[float]:
		var is_lit: bool = _bus.equipment.is_left_lit() if side < 0.0 else _bus.equipment.is_right_lit()
		var arrow: PackedVector2Array = Transform2D(0.0, Vector2(-side, 1.0), 0.0, _arrow_place(side)) * ARROW
		layer.draw_colored_polygon(arrow, Color(0.35, 0.95, 0.45) if is_lit else _OFF)


## Leuchten von links nach rechts: Zeichen, ob sie leuchtet, und Farbe.
func _lamps() -> Array[Array]:
	var equipment: BusEquipment = _bus.equipment
	return [
		[SymbolSheet.Symbol.PARKING, _bus.controls.parking_brake, UiStyle.BAD],
		[SymbolSheet.Symbol.STOP_BRAKE, _bus.is_held_at_stop, UiStyle.ACCENT],
		[SymbolSheet.Symbol.DOORS, not equipment.are_doors_closed(), UiStyle.BAD],
		[SymbolSheet.Symbol.KNEEL, equipment.kneel > 0.0, UiStyle.ACCENT],
		[SymbolSheet.Symbol.LOW_BEAM, equipment.low_beam, UiStyle.GOOD],
		[SymbolSheet.Symbol.CABIN_LIGHT, equipment.cabin_light, UiStyle.TEXT],
		[SymbolSheet.Symbol.WIPER, equipment.wipers.parked_seconds < _WIPED_SECONDS, UiStyle.GOOD],
	]


static func _lamp_area() -> Rect2:
	const COUNT: int = 7
	var width: float = COUNT * _LAMP_STEP + 14.0
	return Rect2(EXTENT.x - width, EXTENT.y - 46.0, width, 46.0)


func _draw_lamps(layer: DrawLayer) -> void:
	var place: Vector2 = _lamp_area().position + Vector2(7.0 + (_LAMP_STEP - _LAMP) * 0.5, 6.0)
	for lamp: Array in _lamps():
		var symbol: SymbolSheet.Symbol = lamp[0]
		var is_lit: bool = lamp[1]
		var color: Color = lamp[2]
		layer.draw_texture_rect_region(
			SymbolSheet.texture(), Rect2(place, Vector2.ONE * _LAMP), SymbolSheet.cell(symbol),
			color.lightened(0.2) if is_lit else _OFF
		)
		place.x += _LAMP_STEP
