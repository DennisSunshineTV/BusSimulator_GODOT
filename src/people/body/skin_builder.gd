class_name SkinBuilder
extends RefCounted
## Sammelt die Oberfläche eines Menschen: Schläuche um Knochen, freie Netze, Gewichte.
##
## Belegung für den Shader: [code]COLOR.a[/code] ist der Werkstoff aus [enum Matter],
## [code]UV[/code] läuft in Metern um den Schlauch und an ihm entlang, [code]UV2.x[/code] ist die
## Stärke des Faltenwurfs, [code]UV2.y[/code] die Verdeckung. [code]CUSTOM0[/code] trägt den Ort am
## Kopf oder am Kleidungsstück, in [code]w[/code] die Kennung aus [enum Part].

enum Matter { SKIN, HEAD, HAIR, WOVEN, DENIM, KNIT, SHELL, LEATHER, METAL }
enum Part { PLAIN, FRONT, HAND, SHOE, BUTTONS, ZIP, SEAMS, RIB, LEG }


## Querschnitt eines Schlauchs.
class Ring:
	extends RefCounted
	var center: Vector3
	var side: Vector3 = Vector3.RIGHT
	var front: Vector3 = Vector3.FORWARD
	## Halbe Breite, Tiefe nach vorn und nach hinten.
	var width: float
	var ahead: float
	var behind: float
	## 2 ist eine Ellipse, größer wird kantiger.
	var power: float = 2.0
	## Absenkung der vorderen Mitte, etwa am Halsausschnitt.
	var dip: float = 0.0
	## Zwei Wölbungen links und rechts der vorderen Mitte.
	var lobes: float = 0.0
	## Öffnung vorn als halber Winkel, für offene Jacken und Kragen.
	var gap: float = 0.0
	## Tiefer reicht die Fläche nicht, etwa eine Schuhsohle.
	var ground: float = -INF
	## Unregelmäßiger Faltenwurf in Metern.
	var crumple: float = 0.0
	var fold: float = 0.3
	var shade: float = 1.0
	var bone: int
	var other: int
	var blend: float = 0.0
	## Anteil, mit dem die Fläche den Oberschenkeln folgt, etwa bei Rock und Mantel.
	var legs: float = 0.0
	## Anteil, mit dem sie seitlich den Schultern folgt.
	var shoulders: float = 0.0

	func lean(tangent: Vector3, p_front: Vector3 = Vector3.FORWARD) -> Ring:
		side = tangent.cross(p_front).normalized()
		front = side.cross(tangent).normalized()
		return self

	func between(p_other: int, p_blend: float) -> Ring:
		other = p_other
		blend = clampf(p_blend, 0.0, 1.0)
		return self

	func with_folds(p_crumple: float, p_fold: float) -> Ring:
		crumple = p_crumple
		fold = p_fold
		return self

	## Punkt auf dem Umfang; [param angle] 0 ist vorn, positiv zur Seite hin.
	func at(angle: float, push: float = 1.0) -> Vector3:
		var ahead_share: float = cos(angle)
		var beside: float = sin(angle)
		var x: float = signf(beside) * pow(absf(beside), 2.0 / power) * width
		var z: float = signf(ahead_share) * pow(absf(ahead_share), 2.0 / power)
		z *= ahead if ahead_share > 0.0 else behind
		if lobes > 0.0:
			var from: float = absf(wrapf(angle, -PI, PI)) - 0.62
			z += lobes * exp(-from * from * 5.0)
		var place: Vector3 = center + side * x * push + front * z * push
		if ahead_share > 0.0:
			place.y -= dip * ahead_share * sqrt(ahead_share)
		place.y = maxf(place.y, ground)
		return place

	func shaded(value: float) -> Ring:
		shade = value
		return self


var vertices: PackedVector3Array = []
var normals: PackedVector3Array = []
var tangents: PackedFloat32Array = []
var colors: PackedColorArray = []
var uvs: PackedVector2Array = []
var extra: PackedVector2Array = []
var custom: PackedFloat32Array = []
var bones: PackedInt32Array = []
var weights: PackedFloat32Array = []
var indices: PackedInt32Array = []
## Versetzt den Faltenwurf von Schlauch zu Schlauch.
var phase: float = 0.0
## Bezugspunkt für CUSTOM0.
var origin: Vector3 = Vector3.ZERO


static func ring(center: Vector3, width: float, ahead: float, behind: float, bone: int) -> Ring:
	var result: Ring = Ring.new()
	result.center = center
	result.width = width
	result.ahead = ahead
	result.behind = behind
	result.bone = bone
	result.other = bone
	return result


## Schlauch durch alle Ringe, in Richtung vom Körper weg. Der Umfang beginnt vorn in der Mitte.
## [param caps] schließt Anfang (1) und Ende (2).
func tube(
	rings: Array[Ring], segments: int, matter: Matter, color: Color, part: Part = Part.PLAIN,
	caps: int = 0
) -> void:
	var first: int = vertices.size()
	var along: float = 0.0
	phase += 1.7
	for number: int in rings.size():
		var here: Ring = rings[number]
		if number > 0:
			along += here.center.distance_to(rings[number - 1].center)
		var reach: float = (here.width * 2.0 + here.ahead + here.behind) * 0.25
		for step: int in segments + 1:
			var angle: float = lerpf(here.gap, TAU - here.gap, step / float(segments))
			var place: Vector3 = _on_ring(here, angle, along)
			var away: float = (angle if angle <= PI else angle - TAU) * reach
			_vertex(place, color, matter, Vector2(away, along), here)
			_tag(place, part)
	_stitch(first, rings.size(), segments + 1, rings[0].gap <= 0.0)
	if caps & 1:
		_close(first, segments, rings[0], true, matter, color, part)
	if caps & 2:
		_close(first + (rings.size() - 1) * (segments + 1), segments, rings[-1], false, matter, color, part)


func _on_ring(here: Ring, angle: float, along: float) -> Vector3:
	if here.crumple <= 0.0:
		return here.at(angle)
	var wave: float = (
		sin(angle * 2.0 + phase * 3.1 + along * 31.0) + sin(angle * 3.0 - phase * 1.7 - along * 47.0)
		+ 0.6 * sin(angle * 5.0 + phase + along * 73.0)
	)
	return here.at(angle, 1.0 + here.crumple * wave * 0.4 / maxf(here.width, 0.01))


func _tag(place: Vector3, part: Part) -> void:
	custom.append_array([place.x - origin.x, place.y - origin.y, place.z - origin.z, float(part)])


func _vertex(place: Vector3, color: Color, matter: Matter, uv: Vector2, here: Ring) -> void:
	const HALF_BLEND: float = 0.05
	vertices.append(place)
	colors.append(Color(color.r, color.g, color.b, (matter + 0.5) / 16.0))
	uvs.append(uv)
	extra.append(Vector2(here.fold, here.shade))
	var third: int = 0
	var fourth: int = 0
	var leaving: float = 0.0
	var right: float = 0.0
	if here.legs > 0.0:
		third = PersonRig.Bone.THIGH_L
		fourth = PersonRig.Bone.THIGH_R
		leaving = here.legs
		right = smoothstep(-HALF_BLEND, HALF_BLEND, place.x)
	elif here.shoulders > 0.0:
		third = PersonRig.Bone.SHOULDER_L
		fourth = PersonRig.Bone.SHOULDER_R
		leaving = here.shoulders * smoothstep(0.02, 0.12, absf(place.x))
		right = 1.0 if place.x > 0.0 else 0.0
	bones.append_array([here.bone, here.other, third, fourth])
	weights.append_array([
		(1.0 - leaving) * (1.0 - here.blend), (1.0 - leaving) * here.blend, leaving * (1.0 - right), leaving * right
	])


## Verbindet ein Raster aus Zeilen und Spalten; rechnet glatte Normalen und Tangenten.
func _stitch(
	first: int, rows: int, columns: int, is_closed: bool, mask: PackedByteArray = []
) -> void:
	normals.resize(vertices.size())
	tangents.resize(vertices.size() * 4)
	for row: int in rows:
		for column: int in columns:
			var at: int = first + row * columns + column
			var before: int = at - 1 if column > 0 else at + columns - 2 if is_closed else at
			var after: int = at + 1 if column < columns - 1 else at - columns + 2 if is_closed else at
			var above: int = at - columns if row > 0 else at
			var below: int = at + columns if row < rows - 1 else at
			var across: Vector3 = vertices[after] - vertices[before]
			if across.length_squared() < 1e-10:
				# Pol: Die ganze Zeile liegt in einem Punkt; die Nachbarzeile gibt die Richtung vor.
				var step: int = columns if row < rows - 1 else -columns
				across = vertices[after + step] - vertices[before + step]
			var normal: Vector3 = across.cross(vertices[below] - vertices[above]).normalized()
			normals[at] = normal
			across = (across - normal * across.dot(normal)).normalized()
			tangents[at * 4] = across.x
			tangents[at * 4 + 1] = across.y
			tangents[at * 4 + 2] = across.z
			tangents[at * 4 + 3] = -1.0
	for row: int in rows - 1:
		for column: int in columns - 1:
			var at: int = first + row * columns + column
			if not mask.is_empty():
				var cell: int = at - first
				if mask[cell] + mask[cell + 1] + mask[cell + columns] + mask[cell + columns + 1] == 0:
					continue
			indices.append_array([at, at + columns, at + 1, at + 1, at + columns, at + columns + 1])


func _close(
	first: int, segments: int, here: Ring, is_start: bool, matter: Matter, color: Color, part: Part
) -> void:
	const DOME: float = 0.35
	var out: Vector3 = here.side.cross(here.front) * (1.0 if is_start else -1.0)
	var center: int = vertices.size()
	var place: Vector3 = here.center + out * minf(here.width, here.ahead) * DOME
	_vertex(place, color, matter, uvs[first], here)
	_tag(place, part)
	normals.append(out)
	tangents.append_array([here.side.x, here.side.y, here.side.z, -1.0])
	for step: int in segments:
		if is_start:
			indices.append_array([center, first + step, first + step + 1])
		else:
			indices.append_array([center, first + step + 1, first + step])


## Freies Netz aus fertigen Punkten in Zeilen. [param chain] nennt Knochen, [param links] je Punkt
## die Stelle in dieser Folge. [param places] landet in CUSTOM0. Zellen, deren Ecken in
## [param mask] alle 0 sind, entfallen. [param folds] landet in UV2.x.
func sheet(
	points: PackedVector3Array, columns: int, tint: Color, matter: Matter, places: PackedVector3Array,
	tag: float, chain: PackedInt32Array, links: PackedFloat32Array = [], shades: PackedFloat32Array = [],
	mask: PackedByteArray = [], folds: PackedFloat32Array = []
) -> void:
	var first: int = vertices.size()
	vertices.append_array(points)
	var paint: Color = Color(tint.r, tint.g, tint.b, (matter + 0.5) / 16.0)
	var row_length: float = 0.0
	for number: int in points.size():
		row_length = 0.0 if number % columns == 0 else row_length + points[number].distance_to(points[number - 1])
		var above: float = 0.0
		if number >= columns:
			above = uvs[first + number - columns].y + points[number].distance_to(points[number - columns])
		colors.append(paint)
		uvs.append(Vector2(row_length, above))
		extra.append(Vector2(
			folds[number] if not folds.is_empty() else 0.0, shades[number] if not shades.is_empty() else 1.0
		))
		custom.append_array([places[number].x, places[number].y, places[number].z, tag])
		var link: float = links[number] if not links.is_empty() else 0.0
		var step: int = mini(floori(link), maxi(chain.size() - 2, 0))
		bones.append_array([chain[step], chain[mini(step + 1, chain.size() - 1)], 0, 0])
		weights.append_array([1.0 - (link - step), link - step, 0.0, 0.0])
	var rows: int = floori(points.size() / float(columns))
	_stitch(first, rows, columns, points[0].is_equal_approx(points[columns - 1]), mask)


func append_to(mesh: ArrayMesh, material: Material) -> void:
	if indices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = extra
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
