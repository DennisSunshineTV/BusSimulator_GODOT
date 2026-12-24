class_name InstrumentPanel
extends Control
## Zeichnet Kombiinstrument und Bordrechner auf den Bildschirm des Armaturenbretts.

const SIZE: Vector2 = Vector2(1100.0, 300.0)
const _WHITE: Color = Color(0.93, 0.95, 0.97)
const _MUTED: Color = Color(0.5, 0.56, 0.62)
const _FACE: Color = Color(0.025, 0.03, 0.038)
const _RING: Color = Color(0.2, 0.24, 0.29)
const _NEEDLE: Color = Color(1.0, 0.25, 0.12)
const _GREEN: Color = Color(0.2, 0.95, 0.4)
const _RED: Color = Color(1.0, 0.18, 0.12)
const _AMBER: Color = Color(1.0, 0.62, 0.08)
const _BLUE: Color = Color(0.25, 0.55, 1.0)
const _DIM: Color = Color(0.1, 0.115, 0.135)
const _START: float = deg_to_rad(135.0)
const _SWEEP: float = deg_to_rad(270.0)

var bus: Bus

var _font: Font = ThemeDB.fallback_font


func _init() -> void:
	size = SIZE


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.008, 0.01, 0.013))
	if bus == null:
		return
	var split: float = SIZE.x * CockpitMesher.CLUSTER_SHARE
	_draw_speed(Vector2(158.0, 152.0), 134.0)
	_draw_power(Vector2(split - 158.0, 152.0), 134.0)
	_draw_center(Rect2(300.0, 14.0, split - 600.0, 272.0))
	_draw_computer(Rect2(split, 0.0, SIZE.x - split, SIZE.y))


func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var extent: Vector2 = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	draw_string(
		_font, at + Vector2(-extent.x * 0.5, font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		font_size, color
	)


func _draw_dial(
	center: Vector2, radius: float, maximum: float, major: float, value: float, label_scale: float
) -> void:
	draw_circle(center, radius, _FACE)
	draw_arc(center, radius, 0.0, TAU, 72, _RING, 3.0, true)
	var steps: int = roundi(maximum / major) * 2
	for step: int in steps + 1:
		var angle: float = _START + _SWEEP * step / steps
		var direction: Vector2 = Vector2.from_angle(angle)
		var is_major: bool = step % 2 == 0
		draw_line(
			center + direction * (radius - 6.0), center + direction * (radius - (22.0 if is_major else 14.0)),
			_WHITE if is_major else _MUTED, 3.0 if is_major else 2.0, true
		)
		if is_major:
			_text(
				center + direction * (radius - 40.0),
				str(roundi(step * 0.5 * major * label_scale)), 19, _WHITE
			)
	var pointer: Vector2 = Vector2.from_angle(_START + _SWEEP * clampf(value / maximum, 0.0, 1.03))
	draw_line(center - pointer * 16.0, center + pointer * (radius - 24.0), _NEEDLE, 5.0, true)
	draw_circle(center, 13.0, Color(0.09, 0.1, 0.12))


func _draw_speed(center: Vector2, radius: float) -> void:
	_draw_dial(center, radius, 120.0, 20.0, bus.speed_kmh(), 1.0)
	_text(center + Vector2(0.0, 52.0), str(roundi(bus.speed_kmh())), 40, _WHITE)
	_text(center + Vector2(0.0, 84.0), "km/h", 17, _MUTED)


func _draw_power(center: Vector2, radius: float) -> void:
	if bus.powertrain.is_electric():
		# Leistungsanzeige: links Rückgewinnung, rechts Abgabe.
		var share: float = clampf(bus.powertrain.load_share * 100.0 + 100.0, 0.0, 200.0)
		_draw_dial(center, radius, 200.0, 200.0, share, 0.0)
		_text(center + Vector2(-62.0, 24.0), "LADEN", 15, _GREEN)
		_text(center + Vector2(62.0, 24.0), "POWER", 15, _AMBER)
		_text(center + Vector2(0.0, 58.0), "%d %%" % roundi(bus.powertrain.load_share * 100.0), 30, _WHITE)
	else:
		_draw_dial(center, radius, 3000.0, 500.0, bus.powertrain.rpm, 0.01)
		_text(center + Vector2(0.0, 52.0), str(roundi(bus.powertrain.rpm / 10.0) * 10), 30, _WHITE)
		_text(center + Vector2(0.0, 84.0), "1/min x100", 15, _MUTED)


func _draw_arrow(center: Vector2, direction: float, is_lit: bool) -> void:
	var points: PackedVector2Array = [
		Vector2(20, 0), Vector2(0, -18), Vector2(0, -8), Vector2(-18, -8), Vector2(-18, 8), Vector2(0, 8),
		Vector2(0, 18),
	]
	for index: int in points.size():
		points[index] = center + points[index] * Vector2(direction, 1.0)
	draw_colored_polygon(points, _GREEN if is_lit else _DIM)


func _draw_center(area: Rect2) -> void:
	var middle: float = area.get_center().x
	var equipment: BusEquipment = bus.equipment
	_draw_arrow(Vector2(area.position.x + 22.0, 34.0), -1.0, equipment.is_left_lit())
	_draw_arrow(Vector2(area.end.x - 22.0, 34.0), 1.0, equipment.is_right_lit())
	_text(Vector2(middle, 82.0), bus.powertrain.gear_label(), 66, _WHITE)
	var lamps: Array[Array] = [
		["P", bus.controls.parking_brake, _RED], ["HALT", bus.is_held_at_stop, _AMBER],
		["TÜR", not equipment.are_doors_closed(), _RED], ["LICHT", equipment.low_beam, _GREEN],
		["TIEF", equipment.kneel > 0.0, _BLUE], ["BREMSE", bus.brake_pressure > 0.05, _AMBER],
	]
	for index: int in lamps.size():
		var column: int = index % 2
		var row: int = floori(index * 0.5)
		var cell: Rect2 = Rect2(
			area.position.x + column * (area.size.x * 0.5 + 2.0), 134.0 + row * 34.0,
			area.size.x * 0.5 - 2.0, 29.0
		)
		var is_lit: bool = lamps[index][1]
		var color: Color = lamps[index][2]
		draw_rect(cell, color.darkened(0.72) if is_lit else _FACE)
		var caption: String = lamps[index][0]
		_text(cell.get_center(), caption, 16, color if is_lit else Color(0.24, 0.27, 0.31))
	_text(Vector2(middle, 262.0), "%06.1f km" % (bus.odometer / 1000.0), 19, _MUTED)


func _draw_computer(area: Rect2) -> void:
	draw_rect(area, Color(0.03, 0.055, 0.09))
	draw_rect(Rect2(area.position, Vector2(area.size.x, 44.0)), Color(0.07, 0.17, 0.3))
	var middle: float = area.get_center().x
	var time: Dictionary = Time.get_time_dict_from_system()
	_text(Vector2(middle, 22.0), "Bordrechner   %02d:%02d" % [time["hour"], time["minute"]], 20, _WHITE)
	var equipment: BusEquipment = bus.equipment
	_text(Vector2(middle, 74.0), "Linie %s" % equipment.line, 28, _AMBER)
	_text(Vector2(middle, 108.0), equipment.destination.left(28), 19, _WHITE)
	# Grundriss mit Türzustand.
	var body: Rect2 = Rect2(area.position.x + 24.0, 166.0, area.size.x - 48.0, 52.0)
	var length: float = bus.spec.length
	for segment: BusSpec.Segment in bus.spec.segments:
		var from: float = body.position.x + segment.front / length * body.size.x
		var to: float = body.position.x + segment.back / length * body.size.x
		draw_rect(Rect2(from, body.position.y, to - from, body.size.y), Color(0.2, 0.27, 0.36))
	for index: int in bus.spec.doors.size():
		var door: BusSpec.Door = bus.spec.doors[index]
		var x: float = body.position.x + (door.station - door.width * 0.5) / length * body.size.x
		var width: float = maxf(12.0, door.width / length * body.size.x)
		var opening: float = equipment.door_opening[index]
		# Vorn ist links; die Türen liegen dann oben.
		draw_rect(
			Rect2(x, body.position.y - 5.0 - opening * 12.0, width, 10.0), _RED if opening > 0.0 else _GREEN
		)
		_text(Vector2(x + width * 0.5, body.position.y + 24.0), str(index + 1), 17, _WHITE)
	_text(Vector2(middle, 250.0), bus.spec.display_name, 18, _MUTED)
	_text(Vector2(middle, 276.0), bus.spec.drive_label.left(32), 14, _MUTED)
