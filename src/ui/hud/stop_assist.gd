class_name StopAssist
extends DrawLayer
## Haltehilfe: zeigt den Bus von oben am Bordstein, wie weit es bis zum Haltepunkt ist und wie
## groß der Spalt zum Einsteigen wird.

const EXTENT: Vector2 = Vector2(520.0, 132.0)

## Strecke vor dem Halt, ab der die Hilfe erscheint, und dahinter, bis sie bleibt.
const _BEFORE: float = 42.0
const _BEHIND: float = 9.0
const _FASTEST: float = 45.0
## Maßstab entlang der Straße und quer dazu; der Spalt ist stark vergrößert.
const _ALONG_SCALE: float = 8.5
const _ACROSS_SCALE: float = 34.0
const _HOLD_X: float = 318.0
const _KERB_Y: float = 100.0
const _GOOD_ALONG: float = 1.0
const _GOOD_GAP: float = 0.45

var _service: LineService
var _opacity: float = 0.0
## Tür zum Haltepunkt: x nach vorn, y Spalt zum Bordstein.
var _door: Vector2 = Vector2.ZERO


func _init() -> void:
	super()
	custom_minimum_size = EXTENT
	modulate.a = 0.0


func show_service(service: LineService) -> void:
	_service = service


func _process(delta: float) -> void:
	var is_wanted: bool = _is_wanted()
	_opacity = move_toward(_opacity, 1.0 if is_wanted else 0.0, delta * 4.0)
	modulate.a = _opacity
	visible = _opacity > 0.0
	if is_wanted:
		_door = _service.door_position(_service.next)
		# Ein halber Bildpunkt längs und quer.
		show_state([_door.snapped(Vector2(0.5 / _ALONG_SCALE, 0.5 / _ACROSS_SCALE))])


func _is_wanted() -> bool:
	if (
		_service == null or _service.phase != LineService.Phase.DRIVING or _service.is_off_route()
		or not _service.is_stop_needed() or not Settings.get_bool(SettingKeys.STOP_ASSIST)
	):
		return false
	var left: float = _service.distance_to_stop()
	return left < _BEFORE and left > -_BEHIND and _service.bus.speed_kmh() < _FASTEST


func _draw() -> void:
	draw_style_box(UiStyle.flat(UiStyle.PANEL, 14), Rect2(Vector2.ZERO, EXTENT))
	var is_along: bool = absf(_door.x) < _GOOD_ALONG
	var is_near: bool = _door.y < _GOOD_GAP
	_draw_stop(is_along)
	_draw_bus(is_near)
	_draw_value("Haltepunkt", _length_text(absf(_door.x), 1), 14.0, is_along)
	_draw_value("Spalt", _length_text(maxf(_door.y, 0.0), 2), 70.0, is_near)


static func _length_text(meters: float, digits: int) -> String:
	return String.num(meters, digits).pad_decimals(digits).replace(".", ",") + " m"


## Bordstein, Haltestellenschild und die Linie, an der die vordere Tür stehen soll.
func _draw_stop(is_good: bool) -> void:
	draw_rect(Rect2(14.0, _KERB_Y, 364.0, 18.0), Color(1.0, 1.0, 1.0, 0.09))
	draw_line(Vector2(14.0, _KERB_Y), Vector2(378.0, _KERB_Y), Color(1.0, 1.0, 1.0, 0.55), 3.0)
	var color: Color = UiStyle.GOOD if is_good else UiStyle.ACCENT
	draw_dashed_line(Vector2(_HOLD_X, 14.0), Vector2(_HOLD_X, _KERB_Y), color, 2.0, 6.0)
	var sign_at: Vector2 = Vector2(_HOLD_X, _KERB_Y + 9.0)
	draw_circle(sign_at, 9.0, Color(0.98, 0.82, 0.1), true, -1.0, true)
	draw_arc(sign_at, 8.0, 0.0, TAU, 30, Color(0.05, 0.45, 0.2), 2.0, true)
	UiStyle.write(
		self, "H", sign_at - Vector2(9.0, UiStyle.height_of(12) * 0.5), 18.0, 12, Color(0.05, 0.4, 0.18),
		UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_CENTER
	)


func _draw_bus(is_near: bool) -> void:
	const LENGTH: float = 128.0
	const WIDTH: float = 34.0
	## Von der Front bis zur Türmitte.
	const FRONT: float = 14.0
	var door_x: float = maxf(_HOLD_X + _door.x * _ALONG_SCALE, 34.0)
	var side: float = _KERB_Y - 2.0 - clampf(_door.y, 0.0, 1.3) * _ACROSS_SCALE
	var body: Rect2 = Rect2(door_x + FRONT - LENGTH, side - WIDTH, LENGTH, WIDTH)
	var shape: StyleBoxFlat = UiStyle.flat(Color(0.86, 0.88, 0.91), 6)
	draw_style_box(shape, body)
	draw_style_box(
		UiStyle.flat(Color(0.12, 0.15, 0.19), 3), Rect2(body.end.x - 7.0, body.position.y + 4.0, 4.0, WIDTH - 8.0)
	)
	var color: Color = UiStyle.GOOD if is_near else UiStyle.ACCENT
	draw_rect(Rect2(door_x - 6.0, side - 4.0, 12.0, 5.0), color)


func _draw_value(caption: String, text: String, top: float, is_good: bool) -> void:
	const LEFT: float = 398.0
	UiStyle.write(self, caption, Vector2(LEFT, top - 2.0), 110.0, 14, UiStyle.TEXT_MUTED)
	UiStyle.write(
		self, text, Vector2(LEFT, top + 14.0), 116.0, 26, UiStyle.GOOD if is_good else UiStyle.TEXT
	)
