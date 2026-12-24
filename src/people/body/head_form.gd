class_name HeadForm
extends RefCounted
## Form eines Kopfs als weich verschmolzene Körper, abgetastet mit Strahlen von innen.
##
## Rechnet in Kopfhöhen: Die Augen liegen auf y = 0, der Scheitel bei 0,5, das Kinn bei -0,5.
## Anders als im Rest des Spiels zeigt z hier nach vorn, zum Gesicht.

## Lage der Augen; der Shader zeichnet sie dort.
const EYE: Vector3 = Vector3(0.137, 0.0, 0.288)

## Steigung der Strahlen je Zeile: Höhe des Ursprungs auf der Achse und Zielhöhe am Gesicht.
const _ROWS: PackedVector2Array = [
	Vector2(0.02, 0.23), Vector2(0.02, 0.195), Vector2(0.02, 0.165), Vector2(0.02, 0.138), Vector2(0.02, 0.114),
	Vector2(0.02, 0.093), Vector2(0.02, 0.075), Vector2(0.02, 0.058), Vector2(0.02, 0.042), Vector2(0.02, 0.026),
	Vector2(0.02, 0.01), Vector2(0.02, -0.006), Vector2(0.02, -0.022), Vector2(0.02, -0.038), Vector2(0.02, -0.056),
	Vector2(0.02, -0.077), Vector2(0.02, -0.099), Vector2(0.02, -0.12), Vector2(0.02, -0.138), Vector2(0.02, -0.152),
	Vector2(0.02, -0.164), Vector2(0.02, -0.175), Vector2(0.02, -0.186), Vector2(0.02, -0.197), Vector2(0.02, -0.208),
	Vector2(0.018, -0.221), Vector2(0.01, -0.234),
	Vector2(-0.01, -0.248), Vector2(-0.03, -0.26), Vector2(-0.045, -0.271), Vector2(-0.06, -0.281), Vector2(-0.073, -0.29),
	Vector2(-0.085, -0.299), Vector2(-0.1, -0.31), Vector2(-0.115, -0.323), Vector2(-0.135, -0.339), Vector2(-0.155, -0.358),
	Vector2(-0.18, -0.38), Vector2(-0.205, -0.405), Vector2(-0.23, -0.43), Vector2(-0.255, -0.454), Vector2(-0.28, -0.475),
	Vector2(-0.31, -0.494), Vector2(-0.34, -0.512), Vector2(-0.37, -0.529), Vector2(-0.405, -0.548), Vector2(-0.45, -0.575),
	Vector2(-0.51, -0.615), Vector2(-0.58, -0.665), Vector2(-0.66, -0.73), Vector2(-0.76, -0.81), Vector2(-0.88, -0.9),
	Vector2(-1.0, -1.0),
]
const _CROWN_ANGLES: PackedFloat32Array = [90.0, 81.0, 72.0, 63.0, 54.5, 46.5, 39.5, 33.0]
const COLUMNS: int = 65

var _skull: Vector3
var _face: Vector3
var _jaw: Vector3
var _jaw_corner: Vector2
var _chin: Vector3
var _chin_at: Vector3
var _cheek: float
var _brow: float
var _nose_tip: Vector3
var _nose_width: float
var _nose_root: float
var _nose_tilt: float
var _lips: float
var _neck: float
var _soft: float


## Höhe der Nasenspitze und Breite der Nase, für den Shader.
static func nose_of(shape: PersonShape) -> Vector2:
	var form: HeadForm = create(shape, 0.25)
	return Vector2(form._nose_tip.y, form._nose_width)


static func lips_of(shape: PersonShape) -> float:
	return create(shape, 0.25)._lips


static func rows() -> int:
	return _CROWN_ANGLES.size() + _ROWS.size()


static func create(shape: PersonShape, neck_radius: float) -> HeadForm:
	var form: HeadForm = HeadForm.new()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = shape.number * 31 + 7
	var vary: Array[float] = []
	for _number: int in 9:
		vary.append(clampf(random.randfn(0.0, 0.5), -1.0, 1.0))
	var female: float = shape.curves
	var child: float = 1.0 if shape.age == PersonShape.Age.CHILD else 0.35 if shape.age == PersonShape.Age.TEEN else 0.0
	form._skull = Vector3(0.33 + 0.012 * child, 0.388, 0.418 - 0.012 * female)
	form._face = Vector3(0.25 + 0.012 * vary[0] - 0.008 * female + 0.012 * shape.build, 0.3, 0.262)
	form._jaw = Vector3(0.214 + 0.016 * vary[1] - 0.024 * female + 0.02 * shape.build, 0.19 - 0.02 * child, 0.232)
	form._jaw_corner = Vector2(0.196 + 0.014 * vary[1] - 0.024 * female - 0.01 * child + 0.012 * shape.build, 0.082)
	form._chin = Vector3(0.1 - 0.018 * female + 0.012 * vary[2], 0.07, 0.082)
	form._chin_at = Vector3(0.0, -0.418 + 0.03 * child, 0.288 - 0.008 * female + 0.014 * vary[3] - 0.02 * child)
	form._cheek = 0.1 + 0.5 * maxf(vary[4], -0.4) + 0.25 * female
	form._brow = 0.058 - 0.014 * female + 0.006 * vary[5] - 0.012 * child
	form._nose_tip = Vector3(0.0, -0.15 + 0.014 * vary[6] + 0.018 * child + 0.008 * female, 0.468 + 0.018 * vary[7] - 0.022 * child - 0.012 * female)
	form._nose_width = 0.045 + 0.006 * vary[8] - 0.004 * female - 0.003 * child + (0.008 if shape.skin.v < 0.6 else 0.0)
	form._nose_root = 0.372 + 0.01 * vary[7] - 0.012 * child - 0.006 * female
	form._nose_tilt = 0.12 * vary[5] + 0.12 * child + 0.06 * female
	form._lips = 1.0 + 0.2 * vary[2] + 0.22 * female + (0.35 if shape.skin.v < 0.6 else 0.0) - (0.3 if shape.age == PersonShape.Age.SENIOR else 0.0)
	form._soft = 0.25 + 0.5 * child + 0.4 * maxf(shape.build, 0.0) + 0.1 * female
	form._neck = neck_radius
	return form


## Oberfläche als Raster: [method rows] Zeilen vom Scheitel zum Halsansatz mit je
## [constant COLUMNS] Punkten, beginnend am Hinterkopf.
func sample() -> PackedVector3Array:
	const FRONT_REACH: float = 0.42
	var result: PackedVector3Array = []
	var above: PackedFloat32Array = []
	above.resize(COLUMNS)
	above.fill(0.2)
	for row: int in rows():
		var origin: Vector3 = Vector3(0.0, 0.02, -0.02)
		var slope: float = 0.0
		if row < _CROWN_ANGLES.size():
			slope = tan(deg_to_rad(minf(_CROWN_ANGLES[row], 89.9)))
		else:
			var ray: Vector2 = _ROWS[row - _CROWN_ANGLES.size()]
			origin.y = ray.x
			origin.z = lerpf(-0.02, -0.1, smoothstep(-0.2, -0.6, ray.x))
			slope = (ray.y - ray.x) / FRONT_REACH
		# Links und rechts sind gleich: nur eine Hälfte abtasten.
		var half: int = floori(COLUMNS * 0.5)
		var line: PackedVector3Array = []
		line.resize(COLUMNS)
		for step: int in half + 1:
			var turn: float = azimuth(half + step)
			var ahead: Vector3 = Vector3(sin(turn), slope, cos(turn)).normalized()
			var reach: float = _leave(origin, ahead, maxf(above[step] * 0.72, 0.08))
			above[step] = reach
			var place: Vector3 = _with_nose(origin + ahead * reach)
			line[half + step] = place
			line[half - step] = Vector3(-place.x, place.y, place.z)
		result.append_array(line)
	return result


## Richtung einer Spalte: 0 vorn, ±π hinten. Im Gesicht liegen die Spalten dichter.
static func azimuth(column: int) -> float:
	var along: float = column / float(COLUMNS - 1) * 2.0 - 1.0
	var size: float = absf(along)
	return signf(along) * PI * (0.4 * size + 0.6 * pow(size, 2.6))


## Weg vom Inneren bis zur Oberfläche.
func _leave(origin: Vector3, ahead: Vector3, from: float) -> float:
	const CLOSE: float = 0.0009
	var travelled: float = from
	var depth: float = -distance(origin + ahead * travelled)
	if depth < 0.0:
		travelled = 0.05
	for _step: int in 26:
		depth = -distance(origin + ahead * travelled)
		if depth < CLOSE:
			break
		travelled += maxf(depth * 0.95, 0.0012)
	return travelled


## Abstand zur Oberfläche, innen negativ.
func distance(p: Vector3) -> float:
	var x: float = absf(p.x)
	var q: Vector3 = Vector3(x, p.y, p.z)
	var d: float = _ellipsoid(q - Vector3(0.0, 0.112, -0.045), _skull)
	d = _join(d, _ellipsoid(q - Vector3(0.0, 0.16, 0.095), Vector3(0.262, 0.245, 0.284)), 0.08)
	var neck_middle: float = lerpf(-0.085, -0.15, clampf((-0.3 - p.y) / 0.6, 0.0, 1.3))
	var neck: float = maxf(Vector2(x, p.z - neck_middle).length() - _neck * (1.0 + 0.1 * smoothstep(-0.7, -1.0, p.y)), p.y + 0.15)
	if p.y > -0.62:
		var face: float = _ellipsoid(q - Vector3(0.0, -0.1, 0.118), _face)
		face = _join(face, _ellipsoid(q - Vector3(0.0, -0.298, 0.118), _jaw), 0.07)
		face = _join(face, (q - Vector3(_jaw_corner.x, -0.235, -0.01)).length() - _jaw_corner.y, 0.12)
		face = _join(face, _ellipsoid(q - _chin_at, _chin), 0.09)
		if p.z > 0.05:
			face = _features(face, q)
		d = _join(d, face, 0.07)
	return _join(d, neck, 0.07)


func _features(from: float, q: Vector3) -> float:
	var d: float = _join(from, _ellipsoid(q - Vector3(0.178, -0.062, 0.205), Vector3(0.082, 0.058, 0.095)) + 0.012 - 0.018 * _cheek, 0.08)
	d = _join(d, _ellipsoid(q - Vector3(0.135, -0.205, 0.2), Vector3(0.115, 0.13, 0.115)) + 0.02 - 0.03 * _soft, 0.09)
	# Brauenbogen, Augenhöhle, Augapfel mit Lidern.
	d = _join(d, _capsule(q, Vector3(0.03, 0.088, 0.322), Vector3(0.175, 0.098, 0.252), _brow, _brow * 0.85), 0.07)
	d = _carve(d, _ellipsoid(q - Vector3(0.132, 0.004, 0.455), Vector3(0.105, 0.082, 0.118)), 0.075)
	d = _join(d, (q - EYE).length() - 0.0585, 0.012)
	# Muskelring um den Mund, Lippen, Mundspalte und Kinnfurche.
	d = _join(d, _ellipsoid(q - Vector3(0.0, -0.283, 0.27), Vector3(0.14, 0.1, 0.122)), 0.06)
	var bow: float = 0.012 * smoothstep(0.0, 0.03, q.x)
	d = _join(d, _ellipsoid(q - Vector3(0.0, -0.274 + bow * 0.5, 0.366), Vector3(0.094, 0.021 * _lips, 0.04)), 0.022)
	d = _join(d, _ellipsoid(q - Vector3(0.0, -0.316, 0.362), Vector3(0.078, 0.024 * _lips, 0.04)), 0.022)
	d = _carve(d, _capsule(q, Vector3(0.0, -0.2935, 0.416), Vector3(0.1, -0.297, 0.352), 0.007, 0.006), 0.012)
	d = _carve(d, _ellipsoid(q - Vector3(0.0, -0.366, 0.425), Vector3(0.09, 0.03, 0.05)), 0.05)
	return d


## Nase als Erhebung über dem Gesicht: Rücken, Spitze, Flügel und Nasenlöcher. Von innen wäre ihre
## Unterseite nicht abzutasten.
func _with_nose(place: Vector3) -> Vector3:
	var x: float = absf(place.x)
	if place.z < 0.2 or x > 0.13 or place.y > 0.08 or place.y < -0.3:
		return place
	var tip: float = _nose_tip.y
	var size: float = _nose_tip.z - 0.383
	# Profil von der Nasenwurzel über die Spitze zum Steg.
	var rise: float = pow(clampf(inverse_lerp(0.055, tip + 0.012, place.y), 0.0, 1.0), 1.15)
	var root: float = 0.24 + 0.35 * clampf((_nose_root - 0.36) / 0.02, 0.0, 1.0)
	rise = lerpf(root * smoothstep(0.075, 0.02, place.y), 1.0, rise)
	var under: float = smoothstep(tip - 0.062, tip - 0.018, place.y)
	var width: float = lerpf(0.05, _nose_width * 1.62, smoothstep(0.03, tip + 0.02, place.y))
	var across: float = pow(maxf(1.0 - pow(x / width, 2.0), 0.0), 1.35)
	var lift: float = size * rise * under * across
	var wing: float = exp(-pow((x - _nose_width * 1.12) / 0.0185, 2.0) - pow((place.y - tip + 0.02) / 0.021, 2.0))
	lift = maxf(lift, 0.0) + 0.4 * size * wing
	lift -= 0.022 * exp(-pow((x - 0.0225) / 0.011, 2.0) - pow((place.y - tip + 0.047) / 0.01, 2.0))
	return place + Vector3(0.0, _nose_tilt * lift, lift)


static func _ellipsoid(p: Vector3, size: Vector3) -> float:
	var outer: float = (p / size).length()
	return outer * (outer - 1.0) / maxf((p / (size * size)).length(), 0.0001)


static func _capsule(p: Vector3, a: Vector3, b: Vector3, radius_a: float, radius_b: float) -> float:
	var axis: Vector3 = b - a
	var share: float = clampf((p - a).dot(axis) / axis.length_squared(), 0.0, 1.0)
	return (p - a - axis * share).length() - lerpf(radius_a, radius_b, share)


static func _join(a: float, b: float, soft: float) -> float:
	var blend: float = maxf(soft - absf(a - b), 0.0) / soft
	return minf(a, b) - blend * blend * soft * 0.25


static func _carve(a: float, b: float, soft: float) -> float:
	var blend: float = maxf(soft - absf(a + b), 0.0) / soft
	return maxf(a, -b) + blend * blend * soft * 0.25
