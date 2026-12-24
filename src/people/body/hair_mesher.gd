class_name HairMesher
extends RefCounted
## Frisuren als Hülle um den Kopf: kurze Schnitte, zurückgebundenes und offen fallendes Haar.
## [code]UV2.x[/code] läuft zu Haaransatz und Spitzen gegen 0; dort löst der Shader die Hülle in
## einzelne Strähnen auf.


## Dicke oben und an den Seiten in Kopfhöhen, Unruhe der Oberfläche.
class Style:
	extends RefCounted
	var top: float
	var side: float
	var tousle: float
	var tousle_size: float

	static func create(p_top: float, p_side: float, p_tousle: float, p_size: float) -> Style:
		var style: Style = Style.new()
		style.top = p_top
		style.side = p_side
		style.tousle = p_tousle
		style.tousle_size = p_size
		return style


const _SKULL_CENTER: Vector3 = Vector3(0.0, 0.112, -0.045)

var _skin: SkinBuilder
var _head: HeadMesher
var _body: BodyProfile
var _shape: PersonShape
var _noise: FastNoiseLite = FastNoiseLite.new()
## Auf dieser Seite liegt der Scheitel: -1 links, 1 rechts.
var _part_side: float
var _has_fringe: bool


static func build(skin: SkinBuilder, head: HeadMesher, body: BodyProfile) -> void:
	var mesher: HairMesher = HairMesher.new()
	mesher._skin = skin
	mesher._head = head
	mesher._body = body
	mesher._shape = body.shape
	mesher._noise.seed = body.shape.number & 0xFFFF
	mesher._noise.frequency = 1.0
	mesher._part_side = 1.0 if body.shape.number % 3 == 0 else -1.0
	mesher._has_fringe = body.shape.curves > 0.4 and body.shape.number % 4 == 1
	var is_covered: bool = body.shape.headwear != PersonShape.Headwear.NONE
	match body.shape.hair:
		PersonShape.Hair.CROP:
			mesher._add_cap(Style.create(0.02, 0.012, 0.15, 22.0), is_covered)
		PersonShape.Hair.SHORT:
			mesher._add_cap(Style.create(0.085, 0.034, 0.42, 13.0), is_covered)
		PersonShape.Hair.PARTED:
			mesher._add_cap(Style.create(0.092, 0.04, 0.22, 9.0), is_covered)
		PersonShape.Hair.CURLY:
			mesher._add_cap(Style.create(0.15, 0.12, 0.6, 15.0), is_covered)
		PersonShape.Hair.BALD:
			mesher._add_cap(Style.create(0.0, 0.018, 0.15, 20.0), is_covered)
		PersonShape.Hair.BOB:
			mesher._add_mane(-0.4, -0.36, is_covered)
		PersonShape.Hair.LONG:
			mesher._add_mane(-0.78, -1.22, is_covered)
		PersonShape.Hair.PONYTAIL:
			mesher._add_cap(Style.create(0.036, 0.022, 0.1, 9.0), is_covered)
			mesher._add_tail()
		PersonShape.Hair.BUN:
			mesher._add_cap(Style.create(0.04, 0.024, 0.12, 9.0), is_covered)
			mesher._add_bun()


## Höhe des Haaransatzes in einer Richtung; 0 ist vorn.
func _hairline(turn: float) -> float:
	const TURNS: PackedFloat32Array = [0.0, 22.0, 42.0, 58.0, 72.0, 84.0, 96.0, 108.0, 122.0, 142.0, 180.0]
	const HEIGHTS: PackedFloat32Array = [0.292, 0.3, 0.31, 0.2, 0.09, -0.075, 0.1, 0.055, -0.13, -0.27, -0.32]
	var degrees: float = rad_to_deg(absf(turn))
	var index: int = 0
	while index < TURNS.size() - 2 and TURNS[index + 1] < degrees:
		index += 1
	var share: float = smoothstep(TURNS[index], TURNS[index + 1], degrees)
	var height: float = lerpf(HEIGHTS[index], HEIGHTS[index + 1], share)
	# Geheimratsecken bei Männern, vor allem im Alter.
	var receding: float = (1.0 - _shape.curves) * (0.1 if _shape.age == PersonShape.Age.SENIOR else 0.035)
	if _shape.age <= PersonShape.Age.TEEN:
		receding = 0.0
	height += receding * exp(-pow((degrees - 34.0) / 16.0, 2.0))
	if _shape.curves > 0.4:
		# Kein Backenbart.
		height = maxf(height, 0.02 if degrees < 92.0 else -1.0)
	return height


func _add_cap(style: Style, is_covered: bool) -> void:
	var points: PackedVector3Array = []
	var links: PackedFloat32Array = []
	var covers: PackedFloat32Array = []
	var shades: PackedFloat32Array = []
	var mask: PackedByteArray = []
	var is_bald: bool = _shape.hair == PersonShape.Hair.BALD
	var last_row: int = HeadForm.rows() - 13
	for row: int in last_row:
		for column: int in HeadForm.COLUMNS:
			var place: Vector3 = _head.surface[row * HeadForm.COLUMNS + column]
			var turn: float = HeadForm.azimuth(column)
			var cover: float = place.y - _hairline(turn)
			if is_bald:
				cover = minf(cover, 0.17 - place.y - 0.12 * cos(turn))
			if is_covered:
				cover = minf(cover, 0.1 - place.y - 0.05 * cos(turn))
			var out: Vector3 = ((place - _SKULL_CENTER) * Vector3(1.0, 0.8, 0.72)).normalized()
			var size: float = lerpf(style.side, style.top, smoothstep(0.12, 0.4, place.y))
			size *= 1.0 + style.tousle * _noise.get_noise_3dv(place * style.tousle_size)
			if _shape.hair == PersonShape.Hair.PARTED:
				var from_part: float = place.x - _part_side * 0.13
				size *= 1.0 - 0.75 * exp(-from_part * from_part * 2200.0) * smoothstep(0.24, 0.32, place.y)
				size *= 1.0 + 0.35 * smoothstep(0.0, -0.3, from_part * _part_side) * smoothstep(0.2, -0.3, place.z - 0.4)
			var grown: float = smoothstep(0.0, 0.085, cover)
			points.append(_head.to_body(place + out * (size * grown - 0.007 * (1.0 - smoothstep(0.0, 0.03, cover)))))
			links.append(HeadMesher.along_chain(place.y))
			covers.append(clampf(cover / 0.07, 0.0, 1.0))
			shades.append(lerpf(0.72, 1.0, grown))
			mask.append(1 if cover > -0.01 else 0)
	_skin.sheet(
		points, HeadForm.COLUMNS, _shape.hair_color, SkinBuilder.Matter.HAIR, points, 0.0, HeadMesher.chain(), links,
		shades, mask, covers
	)


## Öffnung des Haars über dem Gesicht als halber Winkel in einer Höhe.
func _parting(y: float) -> float:
	const HEIGHTS: PackedFloat32Array = [0.33, 0.27, 0.2, 0.1, 0.0, -0.15, -0.35, -0.6, -0.8, -1.1]
	const TURNS: PackedFloat32Array = [0.0, 0.2, 0.62, 0.86, 0.98, 1.06, 1.08, 1.22, 1.6, 2.1]
	if y >= HEIGHTS[0]:
		return 0.0
	var index: int = 0
	while index < HEIGHTS.size() - 2 and HEIGHTS[index + 1] > y:
		index += 1
	var turn: float = lerpf(TURNS[index], TURNS[index + 1], clampf(inverse_lerp(HEIGHTS[index], HEIGHTS[index + 1], y), 0.0, 1.0))
	if _has_fringe:
		turn *= smoothstep(0.13, 0.04, y)
	return turn


## Kopfoberfläche in Richtung [param turn] auf einer (gebrochenen) Rasterzeile.
func _surface_at(row: int, turn: float) -> Vector3:
	var size: float = absf(turn) / PI
	# Umkehrung von HeadForm.azimuth durch Halbierung.
	var low: float = 0.0
	var high: float = 1.0
	for _step: int in 9:
		var middle: float = (low + high) * 0.5
		if 0.4 * middle + 0.6 * pow(middle, 2.6) < size:
			low = middle
		else:
			high = middle
	var column: float = (signf(turn) * low + 1.0) * 0.5 * (HeadForm.COLUMNS - 1)
	var from: int = clampi(floori(column), 0, HeadForm.COLUMNS - 2)
	var start: int = row * HeadForm.COLUMNS + from
	return _head.surface[start].lerp(_head.surface[start + 1], column - from)


## Offenes Haar: liegt am Kopf an und fällt ab der breitesten Stelle frei bis zu den Spitzen.
## [param front_end] und [param back_end] sind die Höhen der Spitzen vorn und hinten.
func _add_mane(front_end: float, back_end: float, is_covered: bool) -> void:
	const HALF: int = 26
	const HEAD_ROWS: PackedInt32Array = [0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 18, 20]
	const FREE_ROWS: int = 12
	const AXIS: float = -0.06
	var columns: int = HALF * 2 + 1
	var points: PackedVector3Array = []
	var links: PackedFloat32Array = []
	var covers: PackedFloat32Array = []
	var shades: PackedFloat32Array = []
	var falls: PackedFloat32Array = []
	falls.resize(columns)
	var heights: PackedFloat32Array = []
	heights.resize(columns)
	for row: int in HEAD_ROWS.size() + FREE_ROWS:
		for column: int in columns:
			var along: float = column / float(columns - 1)
			var place: Vector3
			var edge: float = minf(along, 1.0 - along) * 2.0
			if row < HEAD_ROWS.size():
				var level: float = _surface_at(HEAD_ROWS[row], 0.0).y
				var gap: float = _parting(level)
				var turn: float = lerpf(gap, TAU - gap, along)
				place = _surface_at(HEAD_ROWS[row], wrapf(turn, -PI, PI))
				var out: Vector3 = ((place - _SKULL_CENTER) * Vector3(1.0, 0.8, 0.72)).normalized()
				var size: float = 0.062 + 0.02 * smoothstep(0.35, -0.05, place.y)
				size *= 1.0 + 0.25 * _noise.get_noise_2d(turn * 9.0, place.y * 1.5)
				# Der Scheitel ist eine Kerbe, zum Gesicht hin läuft das Haar dünn aus.
				size *= 1.0 - 0.7 * exp(-pow((place.x - _part_side * 0.06) / 0.022, 2.0)) * smoothstep(0.2, 0.34, place.y)
				size *= lerpf(0.35, 1.0, smoothstep(0.0, 0.16, edge)) if gap > 0.0 else 1.0
				if is_covered:
					size = minf(size, 0.03)
				place += out * size
				falls[column] = Vector2(place.x, place.z - AXIS).length()
				heights[column] = place.y
			else:
				var share: float = (row - HEAD_ROWS.size() + 1) / float(FREE_ROWS)
				var behind: float = smoothstep(0.2, 0.7, edge)
				var end: float = lerpf(front_end, back_end, behind) + 0.03 * _noise.get_noise_1d(column * 3.7)
				var y: float = lerpf(heights[column], end, share)
				var gap: float = _parting(y)
				var turn: float = lerpf(gap, TAU - gap, along)
				place = _hanging(turn, y, falls[column] - 0.05 * (heights[column] - y), AXIS)
			points.append(_head.to_body(place))
			links.append(HeadMesher.along_chain(place.y + 0.12))
			var done: float = row / float(HEAD_ROWS.size() + FREE_ROWS - 1)
			covers.append(clampf((1.0 - done) * 5.0, 0.0, 1.0) * (smoothstep(0.0, 0.05, edge) if row >= 8 else 1.0))
			shades.append(lerpf(0.8, 1.0, smoothstep(0.0, 0.2, edge)))
	_skin.sheet(
		points, columns, _shape.hair_color, SkinBuilder.Matter.HAIR, points, 0.0, HeadMesher.chain(), links, shades, [],
		covers
	)


## Frei fallendes Haar in der Höhe [param y]: höchstens [param reach] von der Achse, aber nie im
## Kopf, im Hals oder in der Kleidung.
func _hanging(turn: float, y: float, reach: float, axis: float) -> Vector3:
	var wave: float = 1.0 + 0.03 * _noise.get_noise_2d(turn * 11.0, y * 4.0)
	var radius: float = maxf(reach, 0.3) * wave
	if y < -0.62:
		var place: Vector3 = _head.to_body(Vector3(0.0, y, 0.0))
		var level: float = inverse_lerp(_body.height_of(0.0), _body.height_of(1.0), place.y)
		var trunk: Vector3 = _body.trunk_point(level, turn, TopMesher.cut_of(_shape).ease_width + 0.012, 0.0)
		var away: Vector2 = Vector2(trunk.x, trunk.z - place.z) / _body.rig.head_size
		radius = maxf(radius, away.length() * smoothstep(-0.62, -0.85, y))
	return Vector3(sin(turn) * radius, y, cos(turn) * radius + axis)


## Pferdeschwanz am Hinterkopf.
func _add_tail() -> void:
	const STOPS: Array[Vector4] = [
		# Höhe, Abstand nach hinten, Breite, Dicke.
		Vector4(0.16, 0.44, 0.045, 0.045), Vector4(0.17, 0.5, 0.034, 0.034), Vector4(0.15, 0.56, 0.06, 0.055),
		Vector4(0.06, 0.605, 0.075, 0.062), Vector4(-0.1, 0.61, 0.08, 0.058), Vector4(-0.3, 0.59, 0.076, 0.05),
		Vector4(-0.5, 0.57, 0.062, 0.04), Vector4(-0.68, 0.56, 0.036, 0.024),
	]
	var rings: Array[SkinBuilder.Ring] = []
	for index: int in STOPS.size():
		var here: Vector4 = STOPS[index]
		var before: Vector4 = STOPS[maxi(index - 1, 0)]
		var after: Vector4 = STOPS[mini(index + 1, STOPS.size() - 1)]
		var ahead: Vector3 = Vector3(0.0, after.x - before.x, after.y - before.y).normalized()
		var ring: SkinBuilder.Ring = SkinBuilder.ring(
			_head.to_body(Vector3(0.0, here.x, -here.y)), here.z * _head_size(), here.w * _head_size(), here.w * _head_size(),
			PersonRig.Bone.HEAD
		).lean(ahead, Vector3.UP if index < 3 else Vector3.BACK)
		ring.between(PersonRig.Bone.NECK, smoothstep(2.0, 7.0, index) * 0.5)
		ring.fold = clampf((STOPS.size() - 1 - index) * 0.4, 0.0, 1.0)
		rings.append(ring)
	_skin.tube(rings, 14, SkinBuilder.Matter.HAIR, _shape.hair_color, SkinBuilder.Part.PLAIN, 1)


func _head_size() -> float:
	return _body.rig.head_size


func _add_bun() -> void:
	var rings: Array[SkinBuilder.Ring] = []
	for step: int in 9:
		var turn: float = lerpf(-PI * 0.49, PI * 0.49, step / 8.0)
		var size: float = cos(turn) * 0.105 * _head_size()
		var place: Vector3 = _head.to_body(Vector3(0.0, 0.2, -0.5 - sin(turn) * 0.075))
		var ring: SkinBuilder.Ring = SkinBuilder.ring(place, size, size, size, PersonRig.Bone.HEAD).lean(Vector3.BACK, Vector3.UP)
		rings.append(ring.with_folds(0.0022, 1.0))
	_skin.tube(rings, 16, SkinBuilder.Matter.HAIR, _shape.hair_color, SkinBuilder.Part.PLAIN, 3)
