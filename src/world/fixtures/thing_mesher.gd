class_name ThingMesher
extends RefCounted
## Werkzeuge für vorgefertigte Gegenstände aus Holz, Stein, Blech und Draht. Jeder steht im
## Ursprung, z zeigt nach vorn.

const WHITE: Color = Color(0.86, 0.86, 0.84)
const DARK: Color = Color(0.09, 0.095, 0.1)
const STEEL: Color = Color(0.55, 0.57, 0.58)
const WOOD: Color = Color(0.47, 0.35, 0.24)
const SAND: Color = Color(0.74, 0.66, 0.5)

var canvas: PlotCanvas
var random: RandomNumberGenerator = RandomNumberGenerator.new()
## Alle Maße gelten relativ zu dieser Lage.
var at: Transform3D = Transform3D.IDENTITY


## [param is_coarse]: schlichte Fassung für die Ferne.
func _init(is_coarse: bool = false) -> void:
	canvas = PlotCanvas.new(Vector3.ZERO, is_coarse)


## Lackierter Quader.
func box(center: Vector3, half: Vector3, color: Color) -> void:
	canvas.paint.add_box(at * center, at.basis * Basis.from_scale(half), color)


## Quader aus einem Baustoff.
func block(center: Vector3, half: Vector3, color: Color, layer: BuildingStyle.Layer) -> void:
	canvas.block(at * center, at.basis * Basis.from_scale(half), color, layer, 0.012 / 7.0)


func timber(center: Vector3, half: Vector3, shade: float = 1.0) -> void:
	block(center, half, WOOD * shade, BuildingStyle.Layer.WOOD)


## Balken zwischen zwei Punkten; [param half] ist die halbe Breite und Höhe des Querschnitts.
func beam(
	from: Vector3, to: Vector3, half: Vector2, color: Color = WOOD,
	layer: BuildingStyle.Layer = BuildingStyle.Layer.WOOD
) -> void:
	canvas.block(at * ((from + to) * 0.5), at.basis * _frame(from, to, half), color, layer, 0.012 / 7.0)


## Lackierte Leiste zwischen zwei Punkten.
func bar(from: Vector3, to: Vector3, half: Vector2, color: Color) -> void:
	canvas.paint.add_box(at * ((from + to) * 0.5), at.basis * _frame(from, to, half), color)


static func _frame(from: Vector3, to: Vector3, half: Vector2) -> Basis:
	var along: Vector3 = (to - from) * 0.5
	var side: Vector3 = along.cross(Vector3.UP)
	side = (side if side.length() > 0.001 else Vector3.BACK).normalized()
	var up: Vector3 = side.cross(along).normalized()
	return Basis(along, up * half.y, side * half.x)


func tube(from: Vector3, to: Vector3, radius: float, color: Color, sides: int = 6) -> void:
	canvas.paint.add_tube(at * from, at * to, radius, radius, sides, color)


## Kegelstumpf mit rundem Querschnitt, oben auf Wunsch geschlossen.
func cone(
	foot: Vector3, height: float, low: float, high: float, color: Color, sides: int = 10,
	is_closed: bool = true
) -> void:
	canvas.paint.add_tube(at * foot, at * (foot + Vector3.UP * height), low, high, sides, color)
	if is_closed:
		disc(foot + Vector3.UP * height, high, Vector3.UP, color, sides)


func disc(center: Vector3, radius: float, normal: Vector3, color: Color, sides: int = 12) -> void:
	var shape: PackedVector2Array = []
	for corner: int in sides:
		shape.append(Vector2.from_angle(TAU * corner / sides) * radius)
	plate(shape, center, normal, color)


## Ebene Form mit der Vorderseite nach [param normal]; y der Form zeigt möglichst nach oben.
func plate(shape: PackedVector2Array, center: Vector3, normal: Vector3, color: Color) -> void:
	var up: Vector3 = Vector3.UP if absf(normal.y) < 0.95 else Vector3.FORWARD
	var right: Vector3 = up.cross(normal).normalized()
	canvas.paint.add_polygon(
		shape, at * Transform3D(Basis(right, normal.cross(right), normal), center), color
	)


## Rechteckige Tafel mit Breite und Höhe.
func panel(size: Vector2, center: Vector3, normal: Vector3, color: Color) -> void:
	var half: Vector2 = size * 0.5
	plate([-half, Vector2(-half.x, half.y), half, Vector2(half.x, -half.y)], center, normal, color)


## Vierseitiger Stumpf von [param low] nach [param high] (halbe Größen), lackiert.
func taper(low: Vector2, high: Vector2, from: float, to: float, color: Color) -> void:
	const RING: Array[Vector2] = [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]
	var top: PackedVector2Array = []
	for side: int in 4:
		var a: Vector2 = RING[side]
		var b: Vector2 = RING[(side + 1) % 4]
		canvas.paint.add_quad(
			at * Vector3(a.x * high.x, to, a.y * high.y), at * Vector3(b.x * high.x, to, b.y * high.y),
			at * Vector3(b.x * low.x, from, b.y * low.y), at * Vector3(a.x * low.x, from, a.y * low.y),
			Rect2(0, 0, 1, 1), color
		)
		top.append(a * high)
	plate(top, Vector3.UP * to, Vector3.UP, color)


## Halbkugelige Kuppel für Polster und Büsche.
func dome(foot: Vector3, size: Vector3, color: Color, sides: int = 7) -> void:
	var rings: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.82, 0.6), Vector2(0.4, 0.92)]
	if canvas.is_coarse:
		rings = [Vector2(1.1, 0.1)]
		sides = canvas.paint.round_sides(maxf(size.x, size.z), sides)
	# Eigener Zufall, damit die Zahl der Ecken nicht verschiebt, was danach kommt.
	var chance: RandomNumberGenerator = RandomNumberGenerator.new()
	chance.seed = random.randi()
	var first: int = canvas.paint.vertices.size()
	var turn: float = chance.randf() * TAU
	for ring: Vector2 in rings:
		for side: int in sides:
			var out: Vector2 = Vector2.from_angle(turn + TAU * side / sides)
			var normal: Vector3 = Vector3(out.x * ring.x, ring.y + 0.15, out.y * ring.x).normalized()
			var bump: float = chance.randf_range(0.88, 1.1)
			canvas.paint.add_vertex(
				at * (foot + Vector3(out.x * ring.x * size.x, ring.y * size.y, out.y * ring.x * size.z) * bump),
				at.basis * normal, Vector2.ZERO, color * chance.randf_range(0.8, 1.15)
			)
	var tip: int = canvas.paint.add_vertex(
		at * (foot + Vector3.UP * size.y), at.basis.y, Vector2.ZERO, color
	)
	for side: int in sides:
		var next: int = (side + 1) % sides
		for ring: int in rings.size() - 1:
			var a: int = first + ring * sides
			canvas.paint.add_triangle(a + side, a + sides + next, a + sides + side)
			canvas.paint.add_triangle(a + side, a + next, a + sides + next)
		var last: int = first + (rings.size() - 1) * sides
		canvas.paint.add_triangle(last + side, last + next, tip)


## Netz oder Geflecht zwischen vier Punkten, von beiden Seiten sichtbar.
func net(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	canvas.wire.add_quad(
		at * a, at * b, at * c, at * d, Rect2(0.0, 0.0, a.distance_to(b), b.distance_to(c)),
		Color(color, 0.5)
	)


## Zwei Dachflächen mit First entlang x. [param half]: halbe Länge, Höhe und halbe Tiefe.
func gable_roof(foot: Vector3, half: Vector3, color: Color, layer: BuildingStyle.Layer) -> void:
	const THICKNESS: float = 0.022
	for side: float in [-1.0, 1.0] as Array[float]:
		var ridge: Vector3 = foot + Vector3(0.0, half.y, 0.0)
		var eave: Vector3 = foot + Vector3(0.0, 0.0, side * half.z)
		var slope: Vector3 = (eave - ridge) * 0.5
		var up: Vector3 = slope.cross(Vector3.RIGHT * side).normalized()
		canvas.block(
			at * ((ridge + eave) * 0.5),
			at.basis * Basis(Vector3.RIGHT * half.x * side, up * THICKNESS, slope),
			color, layer, 0.3
		)
