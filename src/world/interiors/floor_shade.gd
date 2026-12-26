class_name FloorShade
extends RefCounted
## Weiche Schatten unter Möbeln und an den Wänden als kleines Bild des Bodens.

const _CELL: float = 0.1
const _DARK: float = 0.3

var image: Image
## Beginn (xy) und Kehrwert der Größe (zw) in Koordinaten des Raums.
var area: Vector4


static func create(plan: InteriorPlan, canvas: InteriorCanvas) -> FloorShade:
	const MARGIN: float = 0.6
	var result: FloorShade = FloorShade.new()
	var extent: Rect2 = plan.extent().grow(MARGIN)
	var size: Vector2i = Vector2i((extent.size / _CELL).ceil())
	var start: Vector2 = Vector2(extent.position.x, -extent.end.y)
	var image_used: Image = Image.create(size.x, size.y, false, Image.FORMAT_L8)
	image_used.fill(Color.WHITE)
	for index: int in canvas.blocks.size():
		var place: Transform3D = canvas.blocks[index]
		var half: Vector3 = canvas.block_sizes[index] * 0.5
		if place.origin.y - half.y > 0.6:
			continue
		var reach: Vector2 = Vector2(
			absf(place.basis.x.x) * half.x + absf(place.basis.z.x) * half.z,
			absf(place.basis.x.z) * half.x + absf(place.basis.z.z) * half.z
		)
		var from: Vector2 = (Vector2(place.origin.x, place.origin.z) - reach - start) / _CELL
		image_used.fill_rect(
			Rect2i(Vector2i(from.round()), Vector2i((reach * 2.0 / _CELL).round())), Color(_DARK, _DARK, _DARK)
		)
	_darken_outside(image_used, plan, start)
	# Verkleinern und wieder vergrößern zeichnet weich.
	image_used.resize(maxi(2, floori(size.x / 3.0)), maxi(2, floori(size.y / 3.0)), Image.INTERPOLATE_BILINEAR)
	image_used.resize(size.x, size.y, Image.INTERPOLATE_CUBIC)
	result.image = image_used
	var covered: Vector2 = Vector2(size) * _CELL
	result.area = Vector4(start.x, start.y, 1.0 / covered.x, 1.0 / covered.y)
	return result


## Zeilenweise füllen, was außerhalb der Wände liegt.
static func _darken_outside(target: Image, plan: InteriorPlan, start: Vector2) -> void:
	const TONE: Color = Color(0.45, 0.45, 0.45)
	var size: Vector2i = target.get_size()
	for row: int in size.y:
		var depth: float = -(start.y + (row + 0.5) * _CELL)
		var crossings: Array[float] = []
		for edge: int in plan.room.size():
			var a: Vector2 = plan.wall_from(edge)
			var b: Vector2 = plan.wall_to(edge)
			if (a.y > depth) != (b.y > depth):
				crossings.append((b.x - a.x) * (depth - a.y) / (b.y - a.y) + a.x)
		crossings.sort()
		crossings.push_front(start.x - 1.0)
		crossings.append(start.x + size.x * _CELL + 1.0)
		for index: int in range(0, crossings.size() - 1, 2):
			var from: int = clampi(roundi((crossings[index] - start.x) / _CELL), 0, size.x)
			var to: int = clampi(roundi((crossings[index + 1] - start.x) / _CELL), 0, size.x)
			target.fill_rect(Rect2i(from, row, to - from, 1), TONE)
