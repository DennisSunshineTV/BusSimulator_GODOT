class_name InstrumentPanel
extends Control
## Zeichnet Kombiinstrument und Bordrechner auf den Bildschirm des Armaturenbretts.

const SIZE: Vector2 = Vector2(1100.0, 300.0)
## Rundinstrumente; das rechte liegt spiegelbildlich zum linken.
const DIAL_CENTER: Vector2 = Vector2(158.0, 150.0)
const DIAL_RADIUS: float = 134.0
const WHITE: Color = Color(0.93, 0.95, 0.97)
const MUTED: Color = Color(0.5, 0.56, 0.62)
const DIM: Color = Color(0.12, 0.135, 0.155)
const GREEN: Color = Color(0.2, 0.95, 0.4)
const RED: Color = Color(1.0, 0.18, 0.12)
const AMBER: Color = Color(1.0, 0.62, 0.08)
const BLUE: Color = Color(0.3, 0.6, 1.0)
const _NEEDLE: Color = Color(1.0, 0.27, 0.12)
const _RING: Color = Color(0.24, 0.29, 0.35)
const _START: float = deg_to_rad(135.0)
const _SWEEP: float = deg_to_rad(270.0)

var bus: Bus

var _font: Font = ThemeDB.fallback_font
var _face: GradientTexture2D = GradientTexture2D.new()


func _init() -> void:
	size = SIZE
	var shade: Gradient = Gradient.new()
	shade.offsets = [0.0, 0.62, 0.97, 1.0]
	shade.colors = [
		Color(0.055, 0.068, 0.085), Color(0.026, 0.032, 0.042), Color(0.01, 0.013, 0.017), Color(0.01, 0.013, 0.017, 0.0),
	]
	_face.gradient = shade
	_face.width = 256
	_face.height = 256
	_face.fill = GradientTexture2D.FILL_RADIAL
	_face.fill_from = Vector2(0.5, 0.5)
	_face.fill_to = Vector2(1.0, 0.5)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.006, 0.008, 0.011))
	if bus == null:
		return
	var split: float = SIZE.x * CabKit.CLUSTER_SHARE
	_draw_speed(DIAL_CENTER)
	_draw_power(Vector2(split - DIAL_CENTER.x, DIAL_CENTER.y))
	_draw_center(Rect2(304.0, 14.0, split - 608.0, 272.0))
	OnboardScreen.draw(self, bus, Rect2(split, 0.0, SIZE.x - split, SIZE.y))


## Schreibt mittig um [param at]; mit [param width] wird langer Text schmaler gesetzt.
func write(at: Vector2, text: String, font_size: int, color: Color, width: float = INF) -> void:
	var extent: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	if extent > width:
		font_size = floori(font_size * width / extent)
		extent = width
	draw_string(
		_font, at + Vector2(-extent * 0.5, font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		font_size, color
	)


## Schreibt von [param at] nach rechts. Was breiter ist als [param width], wird erst schmaler gesetzt
## und dann gekürzt.
func write_from(at: Vector2, text: String, font_size: int, color: Color, width: float = -1.0) -> void:
	const LEAST: float = 0.75
	var extent: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	if width > 0.0 and extent > width:
		font_size = floori(font_size * maxf(width / extent, LEAST))
	var line: TextLine = TextLine.new()
	line.add_string(text, _font, font_size)
	line.width = width
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.draw(get_canvas_item(), at - Vector2(0.0, line.get_size().y * 0.5), color)


func symbol(center: Vector2, extent: float, which: SymbolSheet.Symbol, color: Color) -> void:
	draw_texture_rect_region(
		SymbolSheet.texture(), Rect2(center - Vector2.ONE * extent * 0.5, Vector2.ONE * extent),
		SymbolSheet.cell(which), color
	)


## Rundinstrument. [param zero] und [param share] sind Anteile der Skala; das farbige Band läuft
## vom Nullpunkt bis zum Zeiger.
func _draw_dial(
	center: Vector2, share: float, zero: float, captions: PackedStringArray, minor: int, color: Color
) -> void:
	const RADIUS: float = DIAL_RADIUS
	draw_texture_rect(_face, Rect2(center - Vector2.ONE * RADIUS, Vector2.ONE * RADIUS * 2.0), false)
	draw_arc(center, RADIUS - 1.0, 0.0, TAU, 96, _RING, 2.0, true)
	draw_arc(center, RADIUS - 8.0, _START, _START + _SWEEP, 80, DIM, 7.0, true)
	var from: float = _START + _SWEEP * minf(zero, share)
	var to: float = _START + _SWEEP * maxf(zero, share)
	if to - from > 0.004:
		draw_arc(center, RADIUS - 8.0, from, to, 64, color, 7.0, true)
		draw_arc(center, RADIUS - 15.0, from, to, 64, Color(color, 0.16), 10.0, true)
	var steps: int = (captions.size() - 1) * minor
	for step: int in steps + 1:
		var direction: Vector2 = Vector2.from_angle(_START + _SWEEP * step / steps)
		var is_major: bool = step % minor == 0
		draw_line(
			center + direction * (RADIUS - 15.0), center + direction * (RADIUS - (30.0 if is_major else 22.0)),
			WHITE if is_major else MUTED, 3.0 if is_major else 1.5, true
		)
		if is_major:
			write(center + direction * (RADIUS - 47.0), captions[floori(step / float(minor))], 19, WHITE)
	var pointer: Vector2 = Vector2.from_angle(_START + _SWEEP * share)
	var across: Vector2 = pointer.orthogonal()
	draw_colored_polygon(
		[
			center - pointer * 18.0 + across * 4.5, center + pointer * (RADIUS - 20.0) + across * 1.2,
			center + pointer * (RADIUS - 20.0) - across * 1.2, center - pointer * 18.0 - across * 4.5,
		], _NEEDLE
	)
	draw_circle(center, 15.0, Color(0.03, 0.035, 0.042), true, -1.0, true)
	draw_arc(center, 15.0, 0.0, TAU, 32, _RING, 2.0, true)


func _draw_speed(center: Vector2) -> void:
	var speed: float = bus.speed_kmh()
	_draw_dial(
		center, clampf(speed / 120.0, 0.0, 1.02), 0.0, ["0", "20", "40", "60", "80", "100", "120"], 4,
		BLUE if speed < bus.spec.top_speed_kmh else AMBER
	)
	write(center + Vector2(0.0, 53.0), str(roundi(speed)), 44, WHITE)
	write(center + Vector2(0.0, 87.0), "km/h", 17, MUTED)


func _draw_power(center: Vector2) -> void:
	var train: Powertrain = bus.powertrain
	if train.is_electric():
		# Leistungsanzeige: links Rückgewinnung, rechts Abgabe.
		var share: float = clampf(train.load_share * 0.75 + 0.25, 0.0, 1.0)
		_draw_dial(center, share, 0.25, ["100", "0", "33", "66", "100"], 4, GREEN if train.load_share < 0.0 else AMBER)
		write(center + Vector2(0.0, 53.0), str(roundi(train.load_share * bus.spec.power_kw)), 38, WHITE)
		write(center + Vector2(0.0, 87.0), "kW", 17, MUTED)
	else:
		_draw_dial(center, clampf(train.rpm / 3000.0, 0.0, 1.0), 0.0, ["0", "5", "10", "15", "20", "25", "30"], 5, BLUE)
		write(center + Vector2(0.0, 53.0), str(roundi(train.rpm / 10.0) * 10), 36, WHITE)
		write(center + Vector2(0.0, 87.0), "1/min", 17, MUTED)


func _draw_arrow(center: Vector2, direction: float, is_lit: bool) -> void:
	var points: PackedVector2Array = [
		Vector2(20, 0), Vector2(0, -18), Vector2(0, -8), Vector2(-18, -8), Vector2(-18, 8), Vector2(0, 8),
		Vector2(0, 18),
	]
	for index: int in points.size():
		points[index] = center + points[index] * Vector2(direction, 1.0)
	draw_colored_polygon(points, GREEN if is_lit else DIM)


func _draw_center(area: Rect2) -> void:
	var middle: float = area.get_center().x
	var equipment: BusEquipment = bus.equipment
	_draw_arrow(Vector2(area.position.x + 20.0, 32.0), -1.0, equipment.is_left_lit())
	_draw_arrow(Vector2(area.end.x - 20.0, 32.0), 1.0, equipment.is_right_lit())
	write(Vector2(middle, 84.0), bus.powertrain.gear_label(), 68, WHITE)
	var lamps: Array[Array] = [
		[SymbolSheet.Symbol.PARKING, bus.controls.parking_brake, RED],
		[SymbolSheet.Symbol.STOP_BRAKE, bus.is_held_at_stop, AMBER],
		[SymbolSheet.Symbol.DOORS, not equipment.are_doors_closed(), RED],
		[SymbolSheet.Symbol.KNEEL, equipment.kneel > 0.0, BLUE],
		[SymbolSheet.Symbol.LOW_BEAM, equipment.low_beam, GREEN],
		[SymbolSheet.Symbol.CABIN_LIGHT, equipment.cabin_light, GREEN],
		[SymbolSheet.Symbol.WIPER, equipment.wipers.mode != WiperDrive.Mode.OFF, GREEN],
		[SymbolSheet.Symbol.HAZARD, equipment.indicator == BusEquipment.Indicator.HAZARD, RED],
	]
	var pitch: float = area.size.x / 4.0
	for index: int in lamps.size():
		var which: SymbolSheet.Symbol = lamps[index][0]
		var is_lit: bool = lamps[index][1]
		var color: Color = lamps[index][2]
		var at: Vector2 = Vector2(
			area.position.x + (index % 4 + 0.5) * pitch, 148.0 + floori(index / 4.0) * 40.0
		)
		symbol(at, 31.0, which, color if is_lit else DIM)
	# Vorrat an Kraftstoff oder Strom.
	var gauge: Rect2 = Rect2(area.position.x + 12.0, 218.0, area.size.x - 24.0, 7.0)
	var energy: float = bus.powertrain.energy
	draw_rect(gauge, DIM)
	draw_rect(
		Rect2(gauge.position, Vector2(gauge.size.x * energy, gauge.size.y)), GREEN if energy > 0.15 else AMBER
	)
	write(
		Vector2(middle, 238.0), "%s %d %%" % ["Akku" if bus.powertrain.is_electric() else "Tank", roundi(energy * 100.0)],
		16, MUTED
	)
	write(Vector2(middle, 264.0), "%06.1f km" % (bus.odometer / 1000.0), 18, MUTED)
