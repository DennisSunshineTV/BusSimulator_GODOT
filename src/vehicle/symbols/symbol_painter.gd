class_name SymbolPainter
extends Control
## Zeichnet die Felder des [SymbolSheet]. Jedes Zeichen misst von -1 bis 1, y zeigt nach unten.

const _SCALE: float = SymbolSheet.CELL * 0.43
const _WHITE: Color = Color.WHITE
const _BLUE: Color = Color(0.02, 0.24, 0.6)
const _RED: Color = Color(0.78, 0.04, 0.05)
const _GREEN: Color = Color(0.0, 0.44, 0.24)
const _INK: Color = Color(0.06, 0.07, 0.08)
const _LINE: float = 0.13

var _font: Font = ThemeDB.fallback_font
## Mitte des Felds, das gerade gezeichnet wird.
var _origin: Vector2 = Vector2.ZERO


func _init() -> void:
	size = SymbolSheet.SIZE


func _draw() -> void:
	for symbol: SymbolSheet.Symbol in SymbolSheet.Symbol.values() as Array[SymbolSheet.Symbol]:
		draw_set_transform(SymbolSheet.cell(symbol).get_center(), 0.0, Vector2.ONE * _SCALE)
		if symbol >= SymbolSheet.Symbol.NO_TALKING:
			_draw_plate(symbol)
		elif symbol >= SymbolSheet.Symbol.WHEELCHAIR:
			_draw_sign(symbol)
		elif symbol >= SymbolSheet.Symbol.START:
			_draw_letter(symbol)
		else:
			_draw_switch(symbol)


func _path(points: PackedVector2Array, color: Color = _WHITE, width: float = _LINE) -> void:
	draw_polyline(points, color, width)
	for point: Vector2 in points:
		draw_circle(point, width * 0.5, color)


func _bow(center: Vector2, radius: float, from: float, to: float, color: Color = _WHITE, width: float = _LINE) -> void:
	draw_arc(center, radius, deg_to_rad(from), deg_to_rad(to), 32, color, width)


func _arrow(from: Vector2, to: Vector2, color: Color = _WHITE, width: float = _LINE) -> void:
	var along: Vector2 = (to - from).normalized()
	var across: Vector2 = along.orthogonal()
	_path([from, to - along * 0.1], color, width)
	draw_colored_polygon(
		[to, to - along * 0.34 + across * 0.23, to - along * 0.34 - across * 0.23], color
	)


func _wave(from: Vector2, to: Vector2, swing: float, color: Color = _WHITE) -> void:
	var points: PackedVector2Array = []
	var across: Vector2 = (to - from).normalized().orthogonal() * swing
	for step: int in 17:
		points.append(from.lerp(to, step / 16.0) + across * sin(step / 16.0 * TAU))
	_path(points, color, _LINE * 0.85)


func _text(center: Vector2, text: String, height: float, color: Color = _WHITE) -> void:
	# Schrift braucht ganze Bildpunkte; dafür wird die Skalierung kurz aufgehoben.
	const UNIT: int = 64
	var extent: Vector2 = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UNIT)
	var share: float = height / UNIT
	var at: Transform2D = Transform2D(
		0.0, Vector2.ONE * share, 0.0, center - Vector2(extent.x * 0.5, -UNIT * 0.36) * share
	)
	draw_set_transform_matrix(_base() * at)
	draw_string(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, UNIT, color)
	draw_set_transform_matrix(_base())


func _base() -> Transform2D:
	return Transform2D(0.0, Vector2.ONE * _SCALE, 0.0, _origin)


func _lamp(tilt: float) -> void:
	var glass: PackedVector2Array = []
	for step: int in 13:
		var angle: float = -PI * 0.5 + PI * step / 12.0
		glass.append(Vector2(0.08 + cos(angle) * 0.72, sin(angle) * 0.62))
	glass.append(glass[0])
	_path(glass)
	for ray: int in 4:
		var y: float = -0.48 + ray * 0.32
		_path([Vector2(-0.14, y), Vector2(-0.86, y + tilt)])


func _windscreen() -> void:
	var outline: PackedVector2Array = [Vector2(-0.9, 0.5), Vector2(-0.62, -0.42)]
	for step: int in 9:
		var x: float = lerpf(-0.62, 0.62, step / 8.0)
		outline.append(Vector2(x, -0.42 - 0.2 * (1.0 - pow(x / 0.62, 2.0))))
	outline.append(Vector2(0.9, 0.5))
	outline.append(outline[0])
	_path(outline)


func _heat(height: float) -> void:
	for x: float in [-0.32, 0.0, 0.32] as Array[float]:
		_wave(Vector2(x, height), Vector2(x, height - 0.62), 0.07)


func _bus(offset: Vector2) -> void:
	for box: PackedVector2Array in [
		PackedVector2Array([Vector2(-0.5, -0.75), Vector2(0.5, -0.75), Vector2(0.5, 0.3), Vector2(-0.5, 0.3), Vector2(-0.5, -0.75)]),
		PackedVector2Array([Vector2(-0.5, -0.12), Vector2(0.5, -0.12)]),
	] as Array[PackedVector2Array]:
		_path(Transform2D(0.0, offset) * box)
	for x: float in [-0.34, 0.34] as Array[float]:
		draw_rect(Rect2(offset + Vector2(x - 0.11, 0.3), Vector2(0.22, 0.2)), _WHITE)


func _draw_switch(symbol: SymbolSheet.Symbol) -> void:
	_origin = SymbolSheet.cell(symbol).get_center()
	match symbol:
		SymbolSheet.Symbol.LOW_BEAM:
			_lamp(0.26)
		SymbolSheet.Symbol.HIGH_BEAM:
			_lamp(0.0)
		SymbolSheet.Symbol.FOG_LIGHT:
			_lamp(0.26)
			_wave(Vector2(-0.5, -0.75), Vector2(-0.5, 0.9), 0.1)
		SymbolSheet.Symbol.CABIN_LIGHT:
			draw_rect(Rect2(-0.8, -0.78, 1.6, 0.16), _WHITE)
			_bow(Vector2(0.0, -0.6), 0.36, 0.0, 180.0)
			for angle: float in [30.0, 60.0, 90.0, 120.0, 150.0] as Array[float]:
				var ray: Vector2 = Vector2.from_angle(deg_to_rad(angle))
				_path([Vector2(0.0, -0.6) + ray * 0.62, Vector2(0.0, -0.6) + ray * 1.35])
		SymbolSheet.Symbol.READING_LIGHT:
			_bow(Vector2(0.0, -0.2), 0.42, 120.0, 420.0)
			_path([Vector2(-0.2, 0.18), Vector2(-0.2, 0.5), Vector2(0.2, 0.5), Vector2(0.2, 0.18)])
			_path([Vector2(-0.12, 0.74), Vector2(0.12, 0.74)])
			for angle: float in [180.0, 225.0, 270.0, 315.0, 360.0] as Array[float]:
				var ray: Vector2 = Vector2.from_angle(deg_to_rad(angle))
				_path([Vector2(0.0, -0.2) + ray * 0.62, Vector2(0.0, -0.2) + ray * 0.85])
		SymbolSheet.Symbol.HAZARD:
			_path([Vector2(0.0, -0.8), Vector2(0.88, 0.65), Vector2(-0.88, 0.65), Vector2(0.0, -0.8)])
			_path([Vector2(0.0, -0.26), Vector2(0.42, 0.4), Vector2(-0.42, 0.4), Vector2(0.0, -0.26)])
		SymbolSheet.Symbol.WIPER:
			_windscreen()
			_path([Vector2(0.0, 0.62), Vector2(0.42, -0.28)])
			_bow(Vector2(0.0, 0.62), 0.72, 205.0, 295.0)
		SymbolSheet.Symbol.WASHER:
			_windscreen()
			_path([Vector2(0.0, 0.8), Vector2(0.0, 0.05)])
			_bow(Vector2(-0.24, 0.05), 0.24, 180.0, 360.0)
			_bow(Vector2(0.24, 0.05), 0.24, 180.0, 360.0)
		SymbolSheet.Symbol.DEFROST:
			_windscreen()
			_heat(0.72)
		SymbolSheet.Symbol.MIRROR_HEATER:
			_path([Vector2(-0.55, -0.8), Vector2(0.55, -0.8), Vector2(0.55, 0.62), Vector2(-0.55, 0.62), Vector2(-0.55, -0.8)])
			_heat(0.4)
		SymbolSheet.Symbol.FAN:
			for blade: int in 4:
				var leaf: PackedVector2Array = []
				for step: int in 13:
					var turn: float = TAU * step / 12.0
					leaf.append(Vector2(0.48 + cos(turn) * 0.36, sin(turn) * 0.2 + 0.1).rotated(PI * 0.5 * blade))
				draw_colored_polygon(leaf.slice(0, 12), _WHITE)
			draw_circle(Vector2.ZERO, 0.15, _WHITE)
		SymbolSheet.Symbol.HEATER:
			for x: float in [-0.5, 0.0, 0.5] as Array[float]:
				_wave(Vector2(x, 0.4), Vector2(x, -0.8), 0.13)
			_path([Vector2(-0.8, 0.72), Vector2(0.8, 0.72)])
		SymbolSheet.Symbol.KNEEL:
			_bus(Vector2(-0.22, 0.05))
			_arrow(Vector2(0.68, -0.6), Vector2(0.68, 0.5))
			_path([Vector2(-0.85, 0.82), Vector2(0.85, 0.82)])
		SymbolSheet.Symbol.RAMP:
			_path([Vector2(-0.8, -0.8), Vector2(-0.8, 0.2), Vector2(-0.3, 0.2), Vector2(0.85, 0.7), Vector2(-0.8, 0.7)])
			_arrow(Vector2(-0.35, -0.2), Vector2(0.6, 0.2))
		SymbolSheet.Symbol.DOORS:
			_path([Vector2(-0.55, 0.8), Vector2(-0.55, -0.8), Vector2(0.55, -0.8), Vector2(0.55, 0.8), Vector2(-0.55, 0.8)])
			_path([Vector2(0.0, -0.8), Vector2(0.0, 0.8)])
			_arrow(Vector2(-0.62, 0.0), Vector2(-1.0, 0.0))
			_arrow(Vector2(0.62, 0.0), Vector2(1.0, 0.0))
		SymbolSheet.Symbol.PARKING, SymbolSheet.Symbol.STOP_BRAKE:
			draw_arc(Vector2.ZERO, 0.6, 0.0, TAU, 40, _WHITE, _LINE)
			_bow(Vector2.ZERO, 0.88, -52.0, 52.0)
			_bow(Vector2.ZERO, 0.88, 128.0, 232.0)
			_text(Vector2.ZERO, "P" if symbol == SymbolSheet.Symbol.PARKING else "H", 0.95)
		SymbolSheet.Symbol.HORN:
			draw_colored_polygon(
				[Vector2(-0.35, -0.12), Vector2(0.5, -0.55), Vector2(0.5, 0.55), Vector2(-0.35, 0.12)], _WHITE
			)
			draw_rect(Rect2(-0.85, -0.16, 0.42, 0.32), _WHITE)
			_bow(Vector2(0.5, 0.0), 0.36, -50.0, 50.0)
		_:
			_path([Vector2(-0.3, -0.45), Vector2(-0.3, 0.0)], _WHITE, 0.02)
			draw_circle(Vector2(0.0, -0.5), 0.3, _WHITE)
			draw_rect(Rect2(-0.3, -0.5, 0.6, 0.5), _WHITE)
			draw_circle(Vector2(0.0, 0.0), 0.3, _WHITE)
			_bow(Vector2(0.0, -0.02), 0.52, 0.0, 180.0)
			_path([Vector2(0.0, 0.5), Vector2(0.0, 0.8)])
			_path([Vector2(-0.35, 0.84), Vector2(0.35, 0.84)])


func _draw_letter(symbol: SymbolSheet.Symbol) -> void:
	_origin = SymbolSheet.cell(symbol).get_center()
	match symbol:
		SymbolSheet.Symbol.START:
			_text(Vector2(0.0, -0.3), "START", 0.56)
			_text(Vector2(0.0, 0.35), "STOP", 0.56)
		SymbolSheet.Symbol.DRIVE:
			_text(Vector2.ZERO, "D", 1.7)
		SymbolSheet.Symbol.NEUTRAL:
			_text(Vector2.ZERO, "N", 1.7)
		SymbolSheet.Symbol.REVERSE:
			_text(Vector2.ZERO, "R", 1.7)
		SymbolSheet.Symbol.TRACTION:
			_text(Vector2.ZERO, "ASR", 0.8)
		SymbolSheet.Symbol.RETARDER:
			draw_arc(Vector2.ZERO, 0.5, 0.0, TAU, 40, _WHITE, _LINE)
			draw_circle(Vector2.ZERO, 0.16, _WHITE)
			_bow(Vector2.ZERO, 0.82, 200.0, 340.0)
			_bow(Vector2.ZERO, 0.82, 20.0, 160.0)
		SymbolSheet.Symbol.MIRROR:
			_path([Vector2(-0.4, -0.6), Vector2(0.4, -0.6), Vector2(0.4, 0.6), Vector2(-0.4, 0.6), Vector2(-0.4, -0.6)])
			_arrow(Vector2(-0.5, 0.0), Vector2(-0.98, 0.0))
			_arrow(Vector2(0.5, 0.0), Vector2(0.98, 0.0))
		SymbolSheet.Symbol.BLIND:
			_path([Vector2(-0.8, -0.8), Vector2(0.8, -0.8)], _WHITE, 0.2)
			draw_rect(Rect2(-0.66, -0.62, 1.32, 0.5), _WHITE)
			_arrow(Vector2(0.0, 0.0), Vector2(0.0, 0.8))
		SymbolSheet.Symbol.HANDSET:
			_bow(Vector2(0.0, 0.75), 1.05, 222.0, 318.0, _WHITE, 0.24)
			draw_circle(Vector2(-0.7, 0.12), 0.24, _WHITE)
			draw_circle(Vector2(0.7, 0.12), 0.24, _WHITE)
		_:
			# Türtaster: Türblatt mit Nummer.
			_path([Vector2(-0.85, 0.75), Vector2(-0.85, -0.75), Vector2(-0.2, -0.75), Vector2(-0.2, 0.75), Vector2(-0.85, 0.75)])
			_path([Vector2(-0.525, -0.75), Vector2(-0.525, 0.75)], _WHITE, 0.09)
			_text(Vector2(0.42, 0.0), str(symbol - SymbolSheet.Symbol.DOOR_1 + 1), 1.35)


func _board(color: Color, width: float = 1.0) -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(14)
	box.corner_detail = 8
	draw_set_transform(_origin)
	draw_style_box(box, Rect2(-_SCALE * width, -_SCALE, _SCALE * width * 2.0, _SCALE * 2.0))
	draw_set_transform_matrix(_base())


func _forbid() -> void:
	draw_circle(Vector2.ZERO, 1.0, _WHITE)


func _forbid_ring() -> void:
	draw_arc(Vector2.ZERO, 0.88, 0.0, TAU, 48, _RED, 0.2)
	draw_line(Vector2(-0.6, -0.6), Vector2(0.6, 0.6), _RED, 0.17)


func _draw_sign(symbol: SymbolSheet.Symbol) -> void:
	_origin = SymbolSheet.cell(symbol).get_center()
	match symbol:
		SymbolSheet.Symbol.WHEELCHAIR:
			_board(_BLUE)
			draw_circle(Vector2(-0.14, -0.7), 0.14, _WHITE)
			_path([Vector2(-0.12, -0.44), Vector2(-0.06, 0.1), Vector2(0.36, 0.1), Vector2(0.58, 0.62), Vector2(0.78, 0.55)], _WHITE, 0.15)
			_path([Vector2(-0.1, -0.18), Vector2(0.3, -0.18)], _WHITE, 0.11)
			_bow(Vector2(-0.08, 0.32), 0.46, 20.0, 232.0, _WHITE, 0.12)
		SymbolSheet.Symbol.PRAM:
			_board(_BLUE)
			var hood: PackedVector2Array = [Vector2(0.0, 0.0)]
			for step: int in 13:
				hood.append(Vector2.from_angle(-PI * 0.5 - PI * 0.5 * step / 12.0) * 0.62)
			draw_colored_polygon(hood, _WHITE)
			var tub: PackedVector2Array = []
			for step: int in 13:
				tub.append(Vector2(0.0, 0.08) + Vector2.from_angle(PI * step / 12.0) * 0.62)
			draw_colored_polygon(tub, _WHITE)
			_path([Vector2(0.58, 0.05), Vector2(0.84, -0.4)], _WHITE, 0.1)
			for x: float in [-0.36, 0.36] as Array[float]:
				draw_circle(Vector2(x, 0.74), 0.15, _WHITE)
		SymbolSheet.Symbol.PRIORITY_SEAT:
			_board(_BLUE)
			draw_circle(Vector2(-0.2, -0.66), 0.16, _WHITE)
			_path([Vector2(-0.22, -0.36), Vector2(-0.16, 0.2), Vector2(0.32, 0.2), Vector2(0.36, 0.74)], _WHITE, 0.2)
			_path([Vector2(-0.5, -0.4), Vector2(-0.42, 0.44), Vector2(0.1, 0.44)], _WHITE, 0.08)
			draw_rect(Rect2(0.42, -0.62, 0.36, 0.12), _WHITE)
			draw_rect(Rect2(0.54, -0.74, 0.12, 0.36), _WHITE)
		SymbolSheet.Symbol.NO_SMOKING:
			_forbid()
			draw_rect(Rect2(-0.62, 0.05, 0.9, 0.18), _INK)
			draw_rect(Rect2(0.34, 0.05, 0.1, 0.18), _INK)
			_wave(Vector2(0.4, -0.05), Vector2(0.4, -0.55), 0.08, _INK)
			_forbid_ring()
		SymbolSheet.Symbol.NO_FOOD:
			_forbid()
			draw_colored_polygon([Vector2(-0.26, -0.02), Vector2(0.26, -0.02), Vector2(0.0, 0.66)], _INK)
			draw_circle(Vector2(0.0, -0.22), 0.29, _INK)
			_forbid_ring()
		SymbolSheet.Symbol.CAMERA:
			_board(_BLUE)
			draw_colored_polygon(
				[Vector2(-0.72, -0.5), Vector2(0.4, -0.2), Vector2(0.28, 0.22), Vector2(-0.84, -0.08)], _WHITE
			)
			draw_circle(Vector2(0.5, 0.06), 0.16, _WHITE)
			_path([Vector2(-0.3, 0.08), Vector2(-0.3, 0.5), Vector2(-0.7, 0.5)], _WHITE, 0.12)
		SymbolSheet.Symbol.EXIT:
			_board(_GREEN)
			draw_rect(Rect2(0.2, -0.72, 0.6, 1.44), _WHITE)
			draw_circle(Vector2(-0.12, -0.56), 0.13, _WHITE)
			_path([Vector2(-0.18, -0.32), Vector2(-0.24, 0.12), Vector2(0.06, 0.34), Vector2(0.02, 0.7)], _WHITE, 0.13)
			_path([Vector2(-0.24, 0.12), Vector2(-0.42, 0.42), Vector2(-0.74, 0.46)], _WHITE, 0.13)
			_path([Vector2(-0.5, 0.02), Vector2(-0.44, -0.24), Vector2(-0.16, -0.32), Vector2(0.08, -0.06)], _WHITE, 0.1)
		SymbolSheet.Symbol.HAMMER:
			_board(_RED)
			_path([Vector2(-0.6, 0.62), Vector2(0.2, -0.2)], _WHITE, 0.16)
			_path([Vector2(-0.08, -0.5), Vector2(0.5, 0.08)], _WHITE, 0.26)
			for crack: Vector2 in [Vector2(0.85, -0.1), Vector2(0.75, -0.6), Vector2(0.3, -0.85)] as Array[Vector2]:
				_path([Vector2(0.48, -0.34), crack], _WHITE, 0.06)
		SymbolSheet.Symbol.FIRST_AID:
			_board(_GREEN)
			draw_rect(Rect2(-0.2, -0.65, 0.4, 1.3), _WHITE)
			draw_rect(Rect2(-0.65, -0.2, 1.3, 0.4), _WHITE)
		SymbolSheet.Symbol.EXTINGUISHER:
			_board(_RED)
			draw_rect(Rect2(-0.1, -0.3, 0.42, 1.0), _WHITE)
			draw_circle(Vector2(0.11, -0.3), 0.21, _WHITE)
			_path([Vector2(0.1, -0.5), Vector2(0.1, -0.68), Vector2(-0.3, -0.62), Vector2(-0.5, 0.1)], _WHITE, 0.1)
		SymbolSheet.Symbol.STOP:
			draw_circle(Vector2.ZERO, 0.98, _RED)
			_text(Vector2.ZERO, "STOP", 0.68)
		SymbolSheet.Symbol.OPEN_DOOR:
			draw_circle(Vector2.ZERO, 0.98, Color(0.03, 0.5, 0.16))
			_path([Vector2(0.0, -0.55), Vector2(0.0, 0.55)], _WHITE, 0.1)
			_arrow(Vector2(-0.16, 0.0), Vector2(-0.72, 0.0))
			_arrow(Vector2(0.16, 0.0), Vector2(0.72, 0.0))
		SymbolSheet.Symbol.ELECTRIC:
			draw_colored_polygon(
				[Vector2(0.22, -0.95), Vector2(-0.5, 0.14), Vector2(-0.06, 0.14), Vector2(-0.24, 0.95), Vector2(0.5, -0.2), Vector2(0.06, -0.2)],
				_WHITE
			)
		SymbolSheet.Symbol.EMBLEM:
			# Gedachtes Zeichen des Herstellers: Vulkankegel über einer Straße.
			draw_arc(Vector2.ZERO, 0.88, 0.0, TAU, 56, _WHITE, 0.1)
			draw_colored_polygon(
				[Vector2(-0.66, 0.12), Vector2(-0.22, -0.42), Vector2(0.0, -0.3), Vector2(0.22, -0.42), Vector2(0.66, 0.12)], _WHITE
			)
			_bow(Vector2(0.0, 1.0), 0.72, 232.0, 308.0, _WHITE, 0.12)
		_:
			_board(_BLUE)
			draw_rect(Rect2(-0.62, -0.38, 1.24, 0.76), _WHITE)
			for hole: int in 5:
				draw_circle(Vector2(0.28, -0.3 + hole * 0.15), 0.035, _BLUE)
			_text(Vector2(-0.18, 0.0), "€", 0.62, _BLUE)


func _draw_plate(symbol: SymbolSheet.Symbol) -> void:
	_origin = SymbolSheet.cell(symbol).get_center()
	const WIDTH: float = 4.42
	match symbol:
		SymbolSheet.Symbol.NO_TALKING:
			_board(Color(0.9, 0.9, 0.88), WIDTH)
			_text(Vector2(0.0, -0.36), "Während der Fahrt bitte nicht", 0.56, _INK)
			_text(Vector2(0.0, 0.36), "mit dem Fahrpersonal sprechen", 0.56, _INK)
		SymbolSheet.Symbol.BREAK_GLASS:
			_board(_RED, WIDTH)
			_text(Vector2(0.0, -0.4), "NOTAUSSTIEG", 0.8)
			_text(Vector2(0.0, 0.44), "Scheibe mit Nothammer einschlagen", 0.46)
		SymbolSheet.Symbol.BOARD_FRONT:
			_text(Vector2.ZERO, "Einstieg bitte vorn", 0.86)
		_:
			_board(Color(0.95, 0.72, 0.05), WIDTH)
			_text(Vector2.ZERO, "Bitte festhalten", 0.9, _INK)
