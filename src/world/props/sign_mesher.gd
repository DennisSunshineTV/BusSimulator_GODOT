class_name SignMesher
extends RefCounted
## Baut Verkehrszeichen aus ebenen Formen nach den Maßen der StVO-Zeichen.

const _RED: Color = Color(0.72, 0.05, 0.06)
const _WHITE: Color = Color(0.88, 0.88, 0.87)
const _YELLOW: Color = Color(0.95, 0.72, 0.05)
const _BLACK: Color = Color(0.04, 0.04, 0.04)
const _BLUE: Color = Color(0.03, 0.2, 0.52)
const _GREEN: Color = Color(0.02, 0.36, 0.17)
const _BACK: Color = Color(0.55, 0.56, 0.57)
const _LIFT: float = 0.003
## Abstand der Tafeln von der Mastachse und der Schrift darüber.
const _MAST_GAP: float = 0.035
const _TEXT_LIFT: float = 0.045
## Tafeln neben dem Mast rücken bis auf Blechstärke zusammen.
const _FREE_PLATE: float = 0.03

## Beschriftungen in Kachelkoordinaten.
var labels: Array[LabelSpec] = []

var _paint: SurfaceBuilder
var _metal: SurfaceBuilder
var _origin: Vector3


func _init(origin: Vector3, paint: SurfaceBuilder, metal: SurfaceBuilder) -> void:
	_origin = origin
	_paint = paint
	_metal = metal


## Mast und Zeichen. [param foot] in Weltkoordinaten, [param facing] zum Verkehr.
func add(point: WorldPoint, foot: Vector3, stacked: bool) -> void:
	var front: Vector3 = Vector3(point.facing.x, 0.0, point.facing.y)
	if front.is_zero_approx():
		front = Vector3.BACK
	var basis: Basis = Basis(Vector3.UP.cross(front), Vector3.UP, front)
	match point.kind:
		WorldTypes.PointKind.GIVE_WAY:
			_add_post(foot, 2.95)
			_add_give_way(foot + Vector3.UP * 2.6, basis)
		WorldTypes.PointKind.STOP_SIGN:
			_add_post(foot, 3.0)
			_add_stop(foot + Vector3.UP * 2.6, basis)
		WorldTypes.PointKind.PRIORITY:
			_add_post(foot, 2.8)
			_add_priority(foot + Vector3.UP * 2.45, basis)
		WorldTypes.PointKind.SPEED_LIMIT:
			_add_post(foot, 2.8)
			_add_speed(foot + Vector3.UP * 2.5, basis, point.text, false)
		WorldTypes.PointKind.SPEED_END:
			_add_post(foot, 2.8)
			_add_speed(foot + Vector3.UP * 2.5, basis, point.text, true)
		WorldTypes.PointKind.CITY_LIMIT:
			_add_town(foot, basis, point.text)
		WorldTypes.PointKind.STREET_NAME:
			if not stacked:
				_add_post(foot, 2.95)
			_add_street(foot + Vector3.UP * (2.72 if stacked else 2.5), point)


func add_crossing_sign(foot: Vector3, front: Vector3) -> void:
	var basis: Basis = Basis(Vector3.UP.cross(front), Vector3.UP, front)
	_add_post(foot, 2.85)
	var center: Vector3 = foot + Vector3.UP * 2.5
	_plate(_rectangle(0.6, 0.6), center, basis, _BLUE, 0)
	_plate([Vector2(-0.24, -0.2), Vector2(0.0, 0.24), Vector2(0.24, -0.2)], center, basis, _WHITE, 1)
	# Fußgänger.
	_plate(_circle(0.032, 8, Vector2(0.0, 0.1)), center, basis, _BLACK, 2)
	_plate(
		[Vector2(-0.03, -0.04), Vector2(-0.028, 0.06), Vector2(0.03, 0.06), Vector2(0.03, -0.04)],
		center, basis, _BLACK, 2
	)
	_plate(
		[Vector2(-0.09, -0.17), Vector2(-0.03, -0.03), Vector2(0.01, -0.04), Vector2(-0.05, -0.17)],
		center, basis, _BLACK, 2
	)
	_plate(
		[Vector2(0.05, -0.17), Vector2(-0.01, -0.04), Vector2(0.03, -0.03), Vector2(0.09, -0.17)],
		center, basis, _BLACK, 2
	)


## Verbot für Fahrzeuge aller Art (Zeichen 250) mit Zusatztafel vor einer Sperre.
func add_closed(foot: Vector3, front: Vector3) -> void:
	var basis: Basis = Basis(Vector3.UP.cross(front), Vector3.UP, front)
	_add_post(foot, 2.45)
	var center: Vector3 = foot + Vector3.UP * 2.1
	_plate(_circle(0.3, 28), center, basis, _RED, 0)
	_plate(_circle(0.215, 28), center, basis, _WHITE, 1)
	var board: Vector3 = foot + Vector3.UP * 1.6
	_plate(_rectangle(0.62, 0.26), board, basis, _BLACK, 0)
	_plate(_rectangle(0.595, 0.235), board, basis, _WHITE, 1)
	write(LabelSpec.create("gesperrt", board + basis.z * _TEXT_LIFT, basis, 0.085, 0.5))


## Haltestellenschild (Zeichen 224) mit Namen und Linien.
func add_bus_stop(foot: Vector3, front: Vector3, stop_name: String, lines: String) -> void:
	_metal.add_tube(foot - _origin, foot + Vector3.UP * 3.1 - _origin, 0.038, 0.038, 8)
	for side: float in [1.0, -1.0] as Array[float]:
		# Zeichen quer zur Straße, damit Fahrer beider Richtungen es sehen.
		var normal: Vector3 = Vector3(-front.z, 0.0, front.x) * side
		var basis: Basis = Basis(Vector3.UP.cross(normal), Vector3.UP, normal)
		var out: Vector3 = foot + front * 0.27
		var center: Vector3 = out + Vector3.UP * 2.8 - normal * _FREE_PLATE
		_plate(_circle(0.225, 24), center, basis, _GREEN, 1, false)
		_plate(_circle(0.19, 24), center, basis, _YELLOW, 2, false)
		for bar: Rect2 in [
			Rect2(-0.1, -0.11, 0.05, 0.22), Rect2(0.05, -0.11, 0.05, 0.22),
			Rect2(-0.06, -0.022, 0.12, 0.044)
		] as Array[Rect2]:
			_plate(_from_rect(bar), center, basis, _GREEN, 3, false)
		var board: Vector3 = out + Vector3.UP * 2.38 - normal * _FREE_PLATE
		_plate(_rectangle(0.5, 0.26), board, basis, _WHITE, 1, false)
		write(LabelSpec.create(
			stop_name, board + Vector3.UP * 0.055 + normal * _TEXT_LIFT, basis, 0.055, 0.46
		))
		write(LabelSpec.create(
			lines, board + Vector3.DOWN * 0.055 + normal * _TEXT_LIFT, basis, 0.055, 0.46, _GREEN
		))
	# Aushangkasten mit Fahrplan zum Gehweg hin.
	var back: Vector3 = -front
	var case_basis: Basis = Basis(Vector3.UP.cross(back), Vector3.UP, back)
	var panel: Vector3 = foot + back * 0.05 + Vector3.UP * 1.45
	_plate(_rectangle(0.42, 0.6), panel, case_basis, _GREEN, 0)
	_plate(_rectangle(0.37, 0.52), panel, case_basis, _WHITE, 1)
	for row: int in 9:
		_plate(
			_from_rect(Rect2(-0.16, 0.13 - row * 0.042, 0.32, 0.012)), panel, case_basis,
			Color(0.25, 0.25, 0.27), 2
		)
	write(LabelSpec.create(
		stop_name, panel + Vector3.UP * 0.2 + back * _TEXT_LIFT, case_basis, 0.035, 0.34
	))


func _add_post(foot: Vector3, height: float) -> void:
	_metal.add_tube(
		foot + Vector3.DOWN * 0.3 - _origin, foot + Vector3.UP * height - _origin, 0.03, 0.03, 8
	)


## Ebene Form vor dem Mast. [param level] hebt aufeinanderliegende Farbflächen ab.
func _plate(
	shape: PackedVector2Array, center: Vector3, basis: Basis, color: Color, level: int,
	with_back: bool = true
) -> void:
	var place: Vector3 = center - _origin + basis.z * (_MAST_GAP + level * _LIFT)
	_paint.add_polygon(shape, Transform3D(basis, place), color)
	if with_back and level == 0:
		var mirrored: PackedVector2Array = []
		for point: Vector2 in shape:
			mirrored.append(Vector2(-point.x, point.y))
		var turned: Basis = Basis(-basis.x, basis.y, -basis.z)
		_paint.add_polygon(mirrored, Transform3D(turned, place - basis.z * 0.002), _BACK)


static func _rectangle(width: float, height: float) -> PackedVector2Array:
	return _from_rect(Rect2(-width * 0.5, -height * 0.5, width, height))


static func _from_rect(rect: Rect2) -> PackedVector2Array:
	return [
		rect.position, Vector2(rect.position.x, rect.end.y), rect.end,
		Vector2(rect.end.x, rect.position.y)
	]


static func _circle(
	radius: float, sides: int, center: Vector2 = Vector2.ZERO, turn: float = 0.0
) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for side: int in sides:
		result.append(center + Vector2.from_angle(turn - TAU * side / sides) * radius)
	return result


func _add_give_way(center: Vector3, basis: Basis) -> void:
	for layer: int in 2:
		var size: float = 1.0 if layer == 0 else 0.68
		var shape: PackedVector2Array = [
			Vector2(-0.45, 0.26) * size, Vector2(0.45, 0.26) * size, Vector2(0.0, -0.52) * size
		]
		_plate(shape, center, basis, _RED if layer == 0 else _WHITE, layer)


func _add_stop(center: Vector3, basis: Basis) -> void:
	_plate(_circle(0.46, 8, Vector2.ZERO, PI / 8.0), center, basis, _WHITE, 0)
	_plate(_circle(0.435, 8, Vector2.ZERO, PI / 8.0), center, basis, _RED, 1)
	write(LabelSpec.create("STOP", center + basis.z * 0.05, basis, 0.26, 0.74, _WHITE))


func _add_priority(center: Vector3, basis: Basis) -> void:
	_plate(_circle(0.42, 4), center, basis, _WHITE, 0)
	_plate(_circle(0.4, 4), center, basis, _BLACK, 1)
	_plate(_circle(0.385, 4), center, basis, _WHITE, 2)
	_plate(_circle(0.27, 4), center, basis, _YELLOW, 3)


func _add_speed(center: Vector3, basis: Basis, number: String, is_end: bool) -> void:
	_plate(_circle(0.3, 28), center, basis, _WHITE if is_end else _RED, 0)
	if is_end:
		for stripe: int in 5:
			var offset: float = (stripe - 2) * 0.035
			var along: Vector2 = Vector2(0.707, 0.707) * 0.27
			var side: Vector2 = Vector2(-0.707, 0.707)
			var width: Vector2 = side * 0.006
			var middle: Vector2 = side * offset
			_plate(
				[middle - along - width, middle - along + width, middle + along + width, middle + along - width],
				center, basis, _BLACK, 2
			)
	else:
		_plate(_circle(0.235, 28), center, basis, _WHITE, 1)
	write(LabelSpec.create(
		number, center + basis.z * 0.043, basis, 0.2, 0.36,
		Color(0.45, 0.45, 0.45) if is_end else _BLACK
	))


## Ortstafel: Vorderseite Ortseingang, Rückseite Ortsausgang.
func _add_town(foot: Vector3, basis: Basis, town: String) -> void:
	for side: float in [-0.42, 0.42] as Array[float]:
		_add_post(foot + basis.x * side, 2.35)
	var center: Vector3 = foot + Vector3.UP * 1.95
	var turned: Basis = Basis(-basis.x, basis.y, -basis.z)
	for face: Basis in [basis, turned] as Array[Basis]:
		_plate(_rectangle(1.1, 0.72), center, face, _BLACK, 0, false)
		_plate(_rectangle(1.06, 0.68), center, face, _YELLOW, 1, false)
	write(LabelSpec.create(
		town, center + basis.y * 0.08 + basis.z * 0.045, basis, 0.13, 0.98
	))
	write(LabelSpec.create(
		"Landkreis Mayen-Koblenz", center - basis.y * 0.17 + basis.z * 0.045, basis, 0.055, 0.98
	))
	write(LabelSpec.create(town, center + turned.z * 0.045, turned, 0.13, 0.98))
	_plate(
		[Vector2(-0.5, -0.3), Vector2(-0.5, -0.255), Vector2(0.5, 0.3), Vector2(0.5, 0.255)],
		center, turned, _RED, 4, false
	)


## Blaues Namensschild parallel zur Straße, beidseitig lesbar.
func _add_street(center: Vector3, point: WorldPoint) -> void:
	var along: Vector3 = Vector3(point.facing.x, 0.0, point.facing.y)
	var width: float = clampf(point.text.length() * 0.06 + 0.16, 0.6, 1.45)
	for side: float in [1.0, -1.0] as Array[float]:
		var right: Vector3 = along * side
		var normal: Vector3 = right.cross(Vector3.UP)
		var basis: Basis = Basis(right, Vector3.UP, normal)
		var middle: Vector3 = center + along * (width * 0.5 + 0.045) - normal * 0.028
		_plate(_rectangle(width, 0.19), middle, basis, _WHITE, 0, false)
		_plate(_rectangle(width - 0.02, 0.17), middle, basis, _BLUE, 1, false)
		write(LabelSpec.create(
			point.text, middle + normal * 0.043, basis, 0.08, width - 0.14, _WHITE
		))


func write(spec: LabelSpec) -> void:
	spec.transform.origin -= _origin
	labels.append(spec)
