class_name Glyph
extends Control
## Gezeichnetes Symbol der Oberfläche auf einem Raster von 24 × 24.

enum Kind {
	CHANGING, SUN, FAIR, CLOUD, RAIN, DOWNPOUR, FOG, SNOW,
	PERSON, CLOCK, PIN, BUS, SETTINGS, WHEEL, EXIT, BACK, NEXT, SWAP, STAR, MAP, RESET, FLAG,
}

const _GRID: float = 24.0

static var _cloud: PackedVector2Array

var kind: Kind
var color: Color = UiStyle.TEXT


## Zeichenstift, der das Raster auf ein Feld abbildet.
class Pen:
	extends RefCounted
	var canvas: CanvasItem
	var origin: Vector2
	var scale: float
	var color: Color
	var width: float

	func at(x: float, y: float) -> Vector2:
		return origin + Vector2(x, y) * scale

	func line(points: PackedVector2Array) -> void:
		canvas.draw_polyline(_placed(points), color, width, true)

	func shape(points: PackedVector2Array) -> void:
		canvas.draw_colored_polygon(_placed(points), color)
		canvas.draw_polyline(_placed(points + PackedVector2Array([points[0]])), color, 1.0, true)

	func arc(x: float, y: float, radius: float, from: float = 0.0, to: float = TAU) -> void:
		canvas.draw_arc(at(x, y), radius * scale, from, to, 40, color, width, true)

	func dot(x: float, y: float, radius: float) -> void:
		canvas.draw_circle(at(x, y), radius * scale, color, true, -1.0, true)

	func _placed(points: PackedVector2Array) -> PackedVector2Array:
		return Transform2D(0.0, Vector2.ONE * scale, 0.0, origin) * points


static func create(p_kind: Kind, extent: float, p_color: Color = UiStyle.TEXT) -> Glyph:
	var glyph: Glyph = Glyph.new()
	glyph.kind = p_kind
	glyph.color = p_color
	glyph.custom_minimum_size = Vector2.ONE * extent
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return glyph


func _draw() -> void:
	draw(self, kind, Rect2(Vector2.ZERO, size), color)


func change(p_kind: Kind, p_color: Color) -> void:
	if p_kind != kind or p_color != color:
		kind = p_kind
		color = p_color
		queue_redraw()


## Zeichnet ein Symbol auf eine beliebige Fläche.
static func draw(canvas: CanvasItem, p_kind: Kind, area: Rect2, p_color: Color) -> void:
	var pen: Pen = Pen.new()
	pen.canvas = canvas
	pen.scale = minf(area.size.x, area.size.y) / _GRID
	pen.origin = area.get_center() - Vector2.ONE * pen.scale * _GRID * 0.5
	pen.color = p_color
	pen.width = maxf(1.7 * pen.scale, 1.3)
	if p_kind <= Kind.SNOW:
		_draw_weather(pen, p_kind)
	else:
		_draw_thing(pen, p_kind)


## Symbol zu einem Wetter; [code]null[/code]-Wetter der Einstellung steht für Wechselhaftes.
static func of_weather(which: Weather.Kind) -> Kind:
	return (Kind.SUN + which) as Kind


static func _draw_weather(pen: Pen, p_kind: Kind) -> void:
	match p_kind:
		Kind.SUN:
			pen.arc(12.0, 12.0, 4.4)
			for ray: int in 8:
				var way: Vector2 = Vector2.from_angle(ray * PI / 4.0)
				pen.line([Vector2(12.0, 12.0) + way * 7.4, Vector2(12.0, 12.0) + way * 10.0])
		Kind.FAIR, Kind.CHANGING:
			var low: float = 1.6 if p_kind == Kind.FAIR else -1.4
			_draw_cloud(pen, Vector2(1.6, low))
			_draw_hidden_sun(pen, Vector2(1.6, low))
			if p_kind == Kind.CHANGING:
				_draw_drops(pen, [8.5, 13.0, 17.5], 19.0, 3.0)
		Kind.CLOUD:
			_draw_cloud(pen, Vector2.ZERO)
		Kind.RAIN:
			_draw_cloud(pen, Vector2(0.0, -3.0))
			_draw_drops(pen, [8.0, 12.5, 17.0], 17.6, 3.6)
		Kind.DOWNPOUR:
			_draw_cloud(pen, Vector2(0.0, -4.0))
			_draw_drops(pen, [6.8, 10.4, 14.0, 17.6], 16.6, 6.0)
		Kind.FOG:
			_draw_cloud(pen, Vector2(0.0, -4.2))
			pen.line([Vector2(4.0, 17.4), Vector2(17.0, 17.4)])
			pen.line([Vector2(7.0, 20.8), Vector2(20.0, 20.8)])
		Kind.SNOW:
			_draw_cloud(pen, Vector2(0.0, -3.4))
			for place: Vector2 in [Vector2(7.6, 18.2), Vector2(12.2, 20.6), Vector2(16.8, 18.2)] as Array[Vector2]:
				for ray: int in 3:
					var way: Vector2 = Vector2.from_angle(ray * PI / 3.0 + PI / 6.0) * 1.7
					pen.line([place - way, place + way])


static func _draw_cloud(pen: Pen, shift: Vector2) -> void:
	var outline: PackedVector2Array = Transform2D(0.0, shift) * _cloud_outline()
	outline.append(outline[0])
	outline.append(outline[1])
	pen.line(outline)


## Umriss aus drei Ballen und einem flachen Boden.
static func _cloud_outline() -> PackedVector2Array:
	if _cloud.is_empty():
		_cloud = _ball(7.4, 14.6, 3.6)
		for ball: PackedVector2Array in [
			_ball(11.6, 11.4, 4.9), _ball(17.0, 14.4, 3.8),
			PackedVector2Array([Vector2(7.4, 13.0), Vector2(17.0, 13.0), Vector2(17.0, 18.2), Vector2(7.4, 18.2)]),
		] as Array[PackedVector2Array]:
			_cloud = Geometry2D.merge_polygons(_cloud, ball)[0]
	return _cloud


static func _ball(x: float, y: float, radius: float) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for step: int in 28:
		result.append(Vector2(x, y) + Vector2.from_angle(step * TAU / 28.0) * radius)
	return result


static func _draw_hidden_sun(pen: Pen, shift: Vector2) -> void:
	var cloud: PackedVector2Array = Transform2D(0.0, shift) * _cloud_outline()
	var covered: PackedVector2Array = Geometry2D.offset_polygon(cloud, 1.4)[0]
	var middle: Vector2 = Vector2(8.2, 8.0)
	var disc: PackedVector2Array = []
	for step: int in 41:
		disc.append(middle + Vector2.from_angle(step * TAU / 40.0) * 3.5)
	for part: PackedVector2Array in Geometry2D.clip_polyline_with_polygon(disc, covered):
		pen.line(part)
	for ray: int in range(3, 8):
		var way: Vector2 = Vector2.from_angle(ray * PI / 4.0)
		pen.line([middle + way * 5.6, middle + way * 7.4])


static func _draw_drops(pen: Pen, places: PackedFloat32Array, top: float, length: float) -> void:
	for x: float in places:
		pen.line([Vector2(x, top), Vector2(x - length * 0.36, top + length)])


static func _draw_thing(pen: Pen, p_kind: Kind) -> void:
	match p_kind:
		Kind.PERSON:
			pen.dot(12.0, 7.6, 3.7)
			var body: PackedVector2Array = [Vector2(4.8, 20.4)]
			for step: int in 17:
				body.append(Vector2(12.0, 20.4) + Vector2(-cos(step * PI / 16.0) * 7.2, -sin(step * PI / 16.0) * 7.0))
			pen.shape(body)
		Kind.CLOCK:
			pen.arc(12.0, 12.0, 8.8)
			pen.line([Vector2(12.0, 6.8), Vector2(12.0, 12.0), Vector2(15.6, 14.2)])
		Kind.PIN:
			var drop: PackedVector2Array = [Vector2(12.0, 21.4)]
			for step: int in 25:
				drop.append(Vector2(12.0, 9.8) + Vector2.from_angle(PI * 0.86 + step * PI * 1.28 / 24.0) * 6.6)
			drop.append(drop[0])
			pen.line(drop)
			pen.arc(12.0, 9.8, 2.3)
		Kind.BUS:
			pen.line(_box(4.4, 4.0, 19.6, 18.4, 2.6))
			pen.line([Vector2(4.4, 12.6), Vector2(19.6, 12.6)])
			pen.dot(8.0, 15.6, 1.1)
			pen.dot(16.0, 15.6, 1.1)
			pen.line([Vector2(7.2, 18.6), Vector2(7.2, 20.8)])
			pen.line([Vector2(16.8, 18.6), Vector2(16.8, 20.8)])
		Kind.SETTINGS:
			for row: int in 3:
				var y: float = 6.0 + row * 6.0
				var knob: float = [15.5, 8.5, 13.5][row]
				pen.line([Vector2(3.6, y), Vector2(knob - 2.3, y)])
				pen.line([Vector2(knob + 2.3, y), Vector2(20.4, y)])
				pen.arc(knob, y, 2.3)
		Kind.WHEEL:
			pen.arc(12.0, 12.0, 9.0)
			pen.arc(12.0, 12.6, 2.4)
			pen.line([Vector2(3.2, 11.0), Vector2(9.7, 12.0)])
			pen.line([Vector2(20.8, 11.0), Vector2(14.3, 12.0)])
			pen.line([Vector2(12.0, 15.0), Vector2(12.0, 21.0)])
		Kind.EXIT:
			pen.line([Vector2(12.6, 4.0), Vector2(4.8, 4.0), Vector2(4.8, 20.0), Vector2(12.6, 20.0)])
			pen.line([Vector2(10.0, 12.0), Vector2(20.4, 12.0)])
			pen.line([Vector2(16.6, 8.0), Vector2(20.6, 12.0), Vector2(16.6, 16.0)])
		Kind.BACK:
			pen.line([Vector2(14.8, 5.6), Vector2(8.4, 12.0), Vector2(14.8, 18.4)])
		Kind.NEXT:
			pen.line([Vector2(9.2, 5.6), Vector2(15.6, 12.0), Vector2(9.2, 18.4)])
		Kind.SWAP:
			pen.line([Vector2(8.0, 19.4), Vector2(8.0, 4.8)])
			pen.line([Vector2(4.4, 8.6), Vector2(8.0, 4.8), Vector2(11.6, 8.6)])
			pen.line([Vector2(16.0, 4.6), Vector2(16.0, 19.2)])
			pen.line([Vector2(12.4, 15.4), Vector2(16.0, 19.2), Vector2(19.6, 15.4)])
		Kind.STAR:
			pen.shape(star(Vector2(12.0, 12.8), 10.0))
		Kind.MAP:
			pen.line([
				Vector2(3.6, 6.4), Vector2(9.2, 4.2), Vector2(14.8, 6.4), Vector2(20.4, 4.2), Vector2(20.4, 17.6),
				Vector2(14.8, 19.8), Vector2(9.2, 17.6), Vector2(3.6, 19.8), Vector2(3.6, 6.4),
			])
			pen.line([Vector2(9.2, 4.2), Vector2(9.2, 17.6)])
			pen.line([Vector2(14.8, 6.4), Vector2(14.8, 19.8)])
		Kind.RESET:
			pen.arc(12.0, 12.4, 7.8, -PI * 0.28, PI * 1.28)
			pen.line([Vector2(5.2, 3.6), Vector2(5.8, 8.6), Vector2(10.8, 8.2)])
		Kind.FLAG:
			pen.line([Vector2(6.0, 21.0), Vector2(6.0, 3.6)])
			pen.line([Vector2(6.0, 4.6), Vector2(18.8, 4.6), Vector2(15.8, 8.8), Vector2(18.8, 13.0), Vector2(6.0, 13.0)])


static func _box(left: float, top: float, right: float, bottom: float, radius: float) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var corners: PackedVector2Array = [
		Vector2(right - radius, top + radius), Vector2(right - radius, bottom - radius),
		Vector2(left + radius, bottom - radius), Vector2(left + radius, top + radius),
	]
	for corner: int in 4:
		for step: int in 6:
			var angle: float = (corner - 1) * PI * 0.5 + step * PI * 0.1
			result.append(corners[corner] + Vector2.from_angle(angle) * radius)
	result.append(result[0])
	return result


## Fünfzackiger Stern mit der Spitze nach oben.
static func star(middle: Vector2, radius: float) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for step: int in 10:
		result.append(middle + Vector2.from_angle(step * PI / 5.0 - PI * 0.5) * radius * (1.0 if step % 2 == 0 else 0.45))
	return result
