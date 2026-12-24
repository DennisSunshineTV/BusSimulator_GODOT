class_name CarMesher
extends RefCounted
## Baut ein geparktes Auto aus Querschnitten seiner [CarShape]. Vorn liegt bei -z, Räder stehen
## auf y = 0. Eine einzige Oberfläche; Farbe und Glanz stehen in den Eckpunkten.

## Rauheit, Metallanteil.
const _LACQUER: Vector2 = Vector2(0.22, 0.15)
const _GLOSS: Vector2 = Vector2(0.04, 0.0)
const _PLASTIC: Vector2 = Vector2(0.65, 0.0)
const _RUBBER: Vector2 = Vector2(0.9, 0.0)
const _ALLOY: Vector2 = Vector2(0.35, 0.75)
## Alpha 0 kennzeichnet Flächen in Wagenfarbe.
const _PAINT: Color = Color(1.0, 1.0, 1.0, 0.0)
const _GLASS: Color = Color(0.09, 0.105, 0.11)
const _BLACK: Color = Color(0.09, 0.09, 0.095)
const _DARK: Color = Color(0.04, 0.04, 0.04)
const _LAMP: Color = Color(0.72, 0.75, 0.78)
const _TAIL: Color = Color(0.42, 0.03, 0.03)
const _RIM: Color = Color(0.62, 0.63, 0.65)
## Punkte eines halben Querschnitts von der Dachmitte bis unter den Schweller.
const _RING: int = 10

## Kennung der Leuchten für den Shader.
const _HEADLAMP: float = 1.0
const _TAIL_LAMP: float = 2.0

var target: SurfaceBuilder = SurfaceBuilder.new()

var _shape: CarShape
var _stations: PackedFloat32Array
var _rings: Array[PackedVector3Array] = []


static func build(id: CarShape.Id) -> SurfaceBuilder:
	var mesher: CarMesher = CarMesher.new()
	mesher._shape = CarShape.create(id)
	mesher._create_body()
	mesher._add_front()
	mesher._add_rear()
	mesher._add_sides()
	mesher._add_wheels()
	return mesher.target


func _finish(gloss: Vector2, lamp: float = 0.0) -> void:
	for _vertex: int in target.vertices.size() - floori(target.custom.size() / 4.0):
		target.add_custom(Vector4(gloss.x, gloss.y, lamp, 0.0))


func _box(center: Vector3, half: Vector3, radius: float, color: Color, gloss: Vector2) -> void:
	ShapeKit.rounded_box(target, Transform3D(Basis.IDENTITY, center), half * 2.0, radius, color, 1)
	_finish(gloss)


func _ring_at(at: float) -> PackedVector3Array:
	var half: float = CarShape.sample(_shape.width, at)
	var top: float = CarShape.sample(_shape.top, at)
	var belt: float = minf(CarShape.sample(_shape.belt, at), top)
	var rise: float = top - belt
	var low: float = _shape.lower_edge(at)
	# Je höher das Dach über den Fenstern, desto stärker neigen sich die Seiten nach innen.
	var roof: float = half * 0.94 - rise * 0.3
	var z: float = at - _shape.length * 0.5
	var crown: float = 0.025
	var shoulder: float = minf(belt, top - 0.04) - 0.045
	# Vorn begrenzen Schulter und Seitenkante den Scheinwerfer.
	var nose: float = 1.0 - smoothstep(CarShape.LAMP_FRONT, 0.75, at)
	shoulder = lerpf(shoulder, top - 0.06, nose)
	var middle: float = lerpf(minf(0.64, belt - 0.12), top - 0.2, nose)
	middle = maxf(middle, low + 0.025)
	var ring: PackedVector3Array = [
		Vector3(0.0, top, z), Vector3(roof * 0.5, top - crown * 0.35, z),
		Vector3(roof * 0.88, top - crown * 1.2, z),
		Vector3(roof, top - minf(0.07, 0.025 + rise * 0.2), z),
		Vector3(half * 0.965, minf(belt, top - 0.04), z),
		Vector3(half * 0.99, shoulder, z), Vector3(half, middle, z),
		Vector3(half * 0.992, maxf(minf(0.42, middle - 0.05), low + 0.012), z), Vector3(half * 0.965, low, z),
		Vector3(half * 0.86, low - 0.015, z)
	]
	return ring


func _create_body() -> void:
	_stations = _shape.stations()
	for at: float in _stations:
		_rings.append(_ring_at(at))
	var normals: Array[PackedVector3Array] = _smooth_normals()
	for side: float in [1.0, -1.0] as Array[float]:
		for step: int in _rings.size() - 1:
			var middle: float = (_stations[step] + _stations[step + 1]) * 0.5
			for band: int in _RING - 1:
				_add_panel(step, band, side, normals, middle)
	# Dunkler Kern gegen Durchblicke unter dem Wagen.
	var half: float = CarShape.sample(_shape.width, _shape.length * 0.5)
	var floor_top: float = _shape.wheel_radius * 1.9
	_box(
		Vector3(0.0, (_shape.sill + floor_top) * 0.5, 0.0),
		Vector3(half * 0.66, (floor_top - _shape.sill) * 0.5, _shape.length * 0.45), 0.02, _DARK, _RUBBER
	)


## Normalen aus den Nachbarpunkten; die Wagenmitte spiegelt sich.
func _smooth_normals() -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	var last: int = _rings.size() - 1
	for step: int in _rings.size():
		var row: PackedVector3Array = []
		for band: int in _RING:
			var ahead: Vector3 = _rings[mini(step + 1, last)][band] - _rings[maxi(step - 1, 0)][band]
			var before: Vector3 = _rings[step][band - 1] if band > 0 else (
				_rings[step][1] * Vector3(-1.0, 1.0, 1.0)
			)
			var down: Vector3 = _rings[step][mini(band + 1, _RING - 1)] - before
			var normal: Vector3 = down.cross(ahead).normalized()
			row.append(normal if normal.dot(Vector3(1.0, 1.0, 0.0)) > 0.0 or band > 7 else -normal)
		result.append(row)
	return result


func _add_panel(
	step: int, band: int, side: float, normals: Array[PackedVector3Array], middle: float
) -> void:
	var color: Color = _PAINT
	var gloss: Vector2 = _LACQUER
	var lamp: float = 0.0
	var is_screen: bool = (
		middle > _shape.windscreen.x and middle < _shape.windscreen.y
		or middle > _shape.rear_window.x and middle < _shape.rear_window.y
	)
	if band >= 8:
		color = _DARK
		gloss = _PLASTIC
	elif band < 2 and is_screen:
		color = _GLASS
		gloss = _GLOSS
	elif band == 5 and middle < CarShape.LAMP_FRONT:
		lamp = _HEADLAMP
		color = _LAMP
		gloss = _GLOSS
	elif _is_tail_lamp(band, middle):
		lamp = _TAIL_LAMP
		color = _TAIL
		gloss = _GLOSS
	elif band == 7:
		color = _BLACK
		gloss = _PLASTIC
	elif band == 3:
		for window: Vector2 in _shape.windows:
			if middle > window.x and middle < window.y:
				color = _GLASS
				gloss = _GLOSS
		if gloss != _GLOSS and _is_between_windows(middle):
			color = _BLACK
			gloss = _GLOSS
	var mirror: Vector3 = Vector3(side, 1.0, 1.0)
	var first: int = target.vertices.size()
	for corner: Vector2i in [
		Vector2i(step, band), Vector2i(step + 1, band), Vector2i(step + 1, band + 1), Vector2i(step, band + 1)
	] as Array[Vector2i]:
		var place: Vector3 = _rings[corner.x][corner.y]
		# Leuchten: Meter ab der Ecke und unter der Schulter.
		var uv: Vector2 = Vector2(
			_lamp_width() + _stations[corner.x], _rings[corner.x][5].y - place.y
		)
		target.add_vertex(place * mirror, normals[corner.x][corner.y] * mirror, uv, color)
	if side < 0.0:
		target.add_triangle(first, first + 1, first + 2)
		target.add_triangle(first, first + 2, first + 3)
	else:
		target.add_triangle(first, first + 2, first + 1)
		target.add_triangle(first, first + 3, first + 2)
	_finish(gloss, lamp)


## Breite des Scheinwerfers in der Front, von der Ecke nach innen.
func _lamp_width() -> float:
	return _rings[0][6].x * 0.34


## Rückleuchten sitzen auf den Ecken; bei Kastenwagen stehen sie senkrecht.
func _is_tail_lamp(band: int, at: float) -> bool:
	if at > _shape.length - 0.03:
		return false
	if band in [2, 3]:
		return at > _shape.rear_window.y + 0.02
	return band in [4, 5] and at > _shape.length - CarShape.LAMP_REAR


## Säulen zwischen den Seitenfenstern sind schwarz abgedeckt.
func _is_between_windows(at: float) -> bool:
	return _shape.windows.size() > 1 and at > _shape.windows[0].x and at < _shape.windows[-1].y


## Schließt den Körper mit einer Fläche quer zur Fahrtrichtung.
func _add_end(ring: PackedVector3Array, facing: float) -> void:
	var first: int = target.vertices.size()
	var normal: Vector3 = Vector3(0.0, 0.0, facing)
	for side: float in [1.0, -1.0] as Array[float]:
		for index: int in _RING:
			target.add_vertex(ring[index] * Vector3(side, 1.0, 1.0), normal, Vector2.ZERO, _PAINT)
	for index: int in _RING - 1:
		var a: int = first + index
		var b: int = first + _RING + index
		if facing > 0.0:
			target.add_triangle(a, a + 1, b + 1)
			target.add_triangle(a, b + 1, b)
		else:
			target.add_triangle(a, b + 1, a + 1)
			target.add_triangle(a, b, b + 1)
	_finish(_LACQUER)


func _add_front() -> void:
	var front: float = -_shape.length * 0.5
	var ring: PackedVector3Array = _rings[0]
	_add_end(ring, -1.0)
	var top: float = ring[0].y
	var half: float = ring[6].x
	# Kühlergrill zwischen den Scheinwerfern, darunter der große Lufteinlass.
	_box(
		Vector3(0.0, top - 0.13, front + 0.008), Vector3(half * 0.66, 0.055, 0.018), 0.012, _BLACK, _PLASTIC
	)
	_box(
		Vector3(0.0, _shape.sill + 0.08, front + 0.008), Vector3(half * 0.84, 0.08, 0.02), 0.015, _BLACK,
		_PLASTIC
	)
	_box(Vector3(0.0, top - 0.13, front - 0.012), Vector3(0.055, 0.042, 0.006), 0.005, _RIM, _ALLOY)
	var size: Vector2 = Vector2(_lamp_width(), ring[5].y - ring[6].y)
	for side: float in [-1.0, 1.0] as Array[float]:
		var a: Vector3 = Vector3(side * (half - size.x), ring[5].y, front - 0.003)
		var b: Vector3 = Vector3(side * half, ring[5].y, front - 0.003)
		var down: Vector3 = Vector3.DOWN * size.y
		if side > 0.0:
			target.add_quad(b, a, a + down, b + down, Rect2(size.x, 0.0, -size.x, size.y), _LAMP)
		else:
			target.add_quad(a, b, b + down, a + down, Rect2(0.0, 0.0, size.x, size.y), _LAMP)
		_finish(_GLOSS, _HEADLAMP)
	_add_plate(Vector3(0.0, _shape.sill + 0.23, front - 0.012), -1.0)


func _add_rear() -> void:
	var rear: float = _shape.length * 0.5
	var ring: PackedVector3Array = _rings[-1]
	_add_end(ring, 1.0)
	var half: float = ring[6].x
	_box(
		Vector3(0.0, _shape.sill + 0.1, rear - 0.005), Vector3(half * 0.86, 0.09, 0.025), 0.015, _BLACK,
		_PLASTIC
	)
	_add_plate(Vector3(0.0, _shape.sill + 0.3, rear + 0.01), 1.0)


## Kennzeichen mit blauem Eurofeld und angedeuteten Zeichen.
func _add_plate(center: Vector3, facing: float) -> void:
	_box(center, Vector3(0.26, 0.055, 0.008), 0.004, Color(0.86, 0.87, 0.86), _PLASTIC)
	var front: Vector3 = Vector3(0.0, 0.0, facing * 0.0095)
	_flat(center + front + Vector3(-0.238 * facing, 0.0, 0.0), Vector2(0.02, 0.05), facing, Color(0.03, 0.12, 0.45), _PLASTIC)
	for letter: int in 7:
		if letter == 3:
			continue
		var x: float = (-0.17 + letter * 0.062) * facing
		_flat(center + front + Vector3(x, 0.0, 0.0), Vector2(0.018, 0.034), facing, Color(0.12, 0.12, 0.13), _PLASTIC)


func _flat(center: Vector3, half: Vector2, facing: float, color: Color, gloss: Vector2) -> void:
	var right: Vector3 = Vector3(half.x * facing, 0.0, 0.0)
	var up: Vector3 = Vector3(0.0, half.y, 0.0)
	target.add_quad(
		center - right + up, center + right + up, center + right - up, center - right - up,
		Rect2(0, 0, 1, 1), color
	)
	_finish(gloss)


## Türfugen, Griffe und Außenspiegel.
func _add_sides() -> void:
	const GAP: float = 0.005
	for side: float in [-1.0, 1.0] as Array[float]:
		var mirror: Vector3 = Vector3(side, 1.0, 1.0)
		for at: float in _shape.seams:
			var ring: PackedVector3Array = _ring_at(at)
			for band: int in range(4, 7):
				var a: Vector3 = ring[band] * mirror + Vector3(side * 0.003, 0.0, 0.0)
				var b: Vector3 = ring[band + 1] * mirror + Vector3(side * 0.003, 0.0, 0.0)
				var along: Vector3 = Vector3(0.0, 0.0, GAP * -side)
				target.add_quad(a - along, a + along, b + along, b - along, Rect2(0, 0, 1, 1), _DARK)
				_finish(_PLASTIC)
		for number: int in mini(_shape.seams.size() - 1, 2):
			var at: float = _shape.seams[number + 1] - 0.16
			var half: float = CarShape.sample(_shape.width, at)
			var height: float = CarShape.sample(_shape.belt, at) - 0.13
			_box(
				Vector3(side * half * 0.997, height, at - _shape.length * 0.5), Vector3(0.012, 0.014, 0.085),
				0.008, _PAINT, _LACQUER
			)
		var stand: float = _shape.windows[0].x + 0.12
		_box(
			Vector3(
				side * (CarShape.sample(_shape.width, stand) + 0.09),
				CarShape.sample(_shape.belt, stand) + 0.07, stand - _shape.length * 0.5
			), Vector3(0.1, 0.065, 0.05), 0.035, _PAINT, _LACQUER
		)


func _add_wheels() -> void:
	const HALF_TREAD: float = 0.1
	var radius: float = _shape.wheel_radius
	for axle: float in [_shape.axles.x, _shape.axles.y] as Array[float]:
		for side: float in [-1.0, 1.0] as Array[float]:
			var half: float = CarShape.sample(_shape.width, axle)
			# Radachse nach außen: +y des Drehkörpers zeigt zur Seite.
			var place: Transform3D = Transform3D(
				Basis(Vector3.BACK, -side * PI * 0.5),
				Vector3(side * (half - HALF_TREAD - 0.035), radius, axle - _shape.length * 0.5)
			)
			ShapeKit.lathe(target, place, [
				Vector2(radius * 0.66, HALF_TREAD * 0.86), Vector2(radius * 0.9, HALF_TREAD),
				Vector2(radius, HALF_TREAD * 0.72), Vector2(radius, -HALF_TREAD)
			], 18, _DARK)
			_finish(_RUBBER)
			ShapeKit.lathe(target, place, [
				Vector2(0.0, HALF_TREAD * 0.3), Vector2(radius * 0.6, HALF_TREAD * 0.2),
				Vector2(radius * 0.67, HALF_TREAD * 0.92), Vector2(radius * 0.7, HALF_TREAD * 0.86)
			], 18, _DARK)
			_finish(_PLASTIC)
			_add_spokes(place, radius, HALF_TREAD)


func _add_spokes(place: Transform3D, radius: float, half_tread: float) -> void:
	const SPOKES: int = 5
	for spoke: int in SPOKES:
		var turn: Basis = Basis(Vector3.UP, TAU * spoke / SPOKES)
		var center: Vector3 = turn * Vector3(0.0, half_tread * 0.72, radius * 0.36)
		ShapeKit.rounded_box(
			target, place * Transform3D(turn, center),
			Vector3(radius * 0.17, half_tread * 0.3, radius * 0.66), 0.008, _RIM, 1
		)
	ShapeKit.lathe(target, place, [
		Vector2(radius * 0.63, half_tread * 0.9), Vector2(radius * 0.7, half_tread * 0.98),
		Vector2(radius * 0.72, half_tread * 0.9)
	], 18, _RIM)
	_finish(_ALLOY)
