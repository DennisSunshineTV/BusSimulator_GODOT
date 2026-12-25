class_name SurfaceBuilder
extends RefCounted
## Sammelt Eckpunkte einer Mesh-Oberfläche. Für Hintergrundthreads geeignet.
##
## Dreiecke werden von vorn gesehen im Uhrzeigersinn erwartet (Godot-Konvention).

## Seiten eines Quaders, die [method add_box] weglassen kann.
const ABOVE: int = 1 << 2
const BELOW: int = 1 << 3
const FRONT: int = 1 << 4
const BACK: int = 1 << 5
const ALL: int = (1 << 6) - 1

var vertices: PackedVector3Array = []
var normals: PackedVector3Array = []
var uvs: PackedVector2Array = []
var colors: PackedColorArray = []
## Vier frei belegbare Werte je Eckpunkt (CUSTOM0 im Shader).
var custom: PackedFloat32Array = []
## Zweite Texturkoordinate; fehlt sie, gilt (0, 0).
var second_uvs: PackedVector2Array = []
## Nummer der Kachel je Eckpunkt in Meshes aus mehreren Kacheln (CUSTOM1 im Shader).
var tiles: PackedFloat32Array = []
var indices: PackedInt32Array = []


func is_empty() -> bool:
	return indices.is_empty()


func add_vertex(position: Vector3, normal: Vector3, uv: Vector2, color: Color = Color.WHITE) -> int:
	vertices.append(position)
	normals.append(normal)
	uvs.append(uv)
	colors.append(color)
	return vertices.size() - 1


func add_custom(value: Vector4) -> void:
	custom.append(value.x)
	custom.append(value.y)
	custom.append(value.z)
	custom.append(value.w)


## Zweite Texturkoordinate des zuletzt ergänzten Punkts.
func add_second_uv(value: Vector2) -> void:
	second_uvs.resize(vertices.size())
	second_uvs[-1] = value


## Ordnet alle seit dem letzten Aufruf ergänzten Punkte einer Kachel zu.
func assign_tile(number: int) -> void:
	var added: PackedFloat32Array = []
	added.resize(vertices.size() - tiles.size())
	added.fill(number)
	tiles.append_array(added)


func add_triangle(a: int, b: int, c: int) -> void:
	indices.append(a)
	indices.append(b)
	indices.append(c)


## Ebenes Viereck; Ecken von vorn gesehen im Uhrzeigersinn, UV-Rechteck von a nach c.
func add_quad(
	a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, color: Color = Color.WHITE
) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	var first: int = add_vertex(a, normal, uv.position, color)
	add_vertex(b, normal, Vector2(uv.end.x, uv.position.y), color)
	add_vertex(c, normal, uv.end, color)
	add_vertex(d, normal, Vector2(uv.position.x, uv.end.y), color)
	add_triangle(first, first + 1, first + 2)
	add_triangle(first, first + 2, first + 3)


## Quader; [param basis] enthält die halben Kantenlängen als Achsen. [param hidden] nennt
## unsichtbare Seiten: [constant ABOVE] bei +y, [constant FRONT] bei +z und so weiter.
func add_box(center: Vector3, basis: Basis, color: Color = Color.WHITE, hidden: int = 0) -> void:
	for axis: int in 3:
		var n: Vector3 = basis[axis]
		var u: Vector3 = basis[(axis + 1) % 3]
		var v: Vector3 = basis[(axis + 2) % 3]
		var size: Rect2 = Rect2(0.0, 0.0, u.length() * 2.0, v.length() * 2.0)
		if hidden & 1 << axis * 2 == 0:
			add_quad(center + n - u + v, center + n + u + v, center + n + u - v, center + n - u - v, size, color)
		if hidden & 2 << axis * 2 == 0:
			add_quad(center - n + u + v, center - n - u + v, center - n - u - v, center - n + u - v, size, color)


## Übernimmt alle Dreiecke einer anderen Oberfläche mit denselben Angaben, um [param offset] verschoben.
func append_moved(other: SurfaceBuilder, offset: Vector3) -> void:
	var base: int = vertices.size()
	vertices.append_array(Transform3D(Basis.IDENTITY, offset) * other.vertices)
	normals.append_array(other.normals)
	uvs.append_array(other.uvs)
	colors.append_array(other.colors)
	custom.append_array(other.custom)
	if not other.second_uvs.is_empty():
		second_uvs.resize(base)
		second_uvs.append_array(other.second_uvs)
	for index: int in other.indices:
		indices.append(base + index)


func append_to(mesh: ArrayMesh, material: Material, with_tangents: bool = false) -> void:
	if is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var flags: int = 0
	if not custom.is_empty():
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if not tiles.is_empty():
		arrays[Mesh.ARRAY_CUSTOM1] = tiles
		flags |= Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	if not second_uvs.is_empty():
		second_uvs.resize(vertices.size())
		arrays[Mesh.ARRAY_TEX_UV2] = second_uvs
	if with_tangents:
		arrays[Mesh.ARRAY_TANGENT] = tangents()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


## Tangenten aus dem ersten UV-Dreieck je Eckpunkt; genügt für ebene Flächen.
func tangents() -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	result.resize(vertices.size() * 4)
	for index: int in range(0, indices.size(), 3):
		var a: int = indices[index]
		var b: int = indices[index + 1]
		var c: int = indices[index + 2]
		var edge1: Vector3 = vertices[b] - vertices[a]
		var edge2: Vector3 = vertices[c] - vertices[a]
		var uv1: Vector2 = uvs[b] - uvs[a]
		var uv2: Vector2 = uvs[c] - uvs[a]
		var area: float = uv1.cross(uv2)
		if absf(area) < 0.0000001:
			continue
		var tangent: Vector3 = ((edge1 * uv2.y - edge2 * uv1.y) / area).normalized()
		var bitangent: Vector3 = (edge2 * uv1.x - edge1 * uv2.x) / area
		for corner: int in [a, b, c] as Array[int]:
			var side: float = -1.0 if normals[corner].cross(tangent).dot(bitangent) > 0.0 else 1.0
			result[corner * 4] = tangent.x
			result[corner * 4 + 1] = tangent.y
			result[corner * 4 + 2] = tangent.z
			result[corner * 4 + 3] = side
	return result


func bounds() -> AABB:
	if vertices.is_empty():
		return AABB()
	var result: AABB = AABB(vertices[0], Vector3.ZERO)
	for vertex: Vector3 in vertices:
		result = result.expand(vertex)
	return result


## Dreiecke für Kollisionsformen.
func faces() -> PackedVector3Array:
	var result: PackedVector3Array = []
	result.resize(indices.size())
	for index: int in indices.size():
		result[index] = vertices[indices[index]]
	return result


## Seitenzahl für eine Rundung; [CoarseBuilder] kommt mit weniger aus.
func round_sides(_radius: float, sides: int) -> int:
	return sides


## Runder Stab mit gleichmäßig verteilten Seiten, an den Enden offen.
func add_tube(
	from: Vector3, to: Vector3, radius_from: float, radius_to: float, sides: int,
	color: Color = Color.WHITE
) -> void:
	var axis: Vector3 = (to - from).normalized()
	var helper: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u: Vector3 = axis.cross(helper).normalized()
	var v: Vector3 = u.cross(axis)
	var first: int = vertices.size()
	for side: int in sides + 1:
		var angle: float = TAU * side / sides
		var normal: Vector3 = u * cos(angle) + v * sin(angle)
		add_vertex(from + normal * radius_from, normal, Vector2(side / float(sides), 0.0), color)
		add_vertex(to + normal * radius_to, normal, Vector2(side / float(sides), 1.0), color)
	for side: int in sides:
		var index: int = first + side * 2
		add_triangle(index, index + 2, index + 3)
		add_triangle(index, index + 3, index + 1)


## Ebenes Vieleck in der xy-Ebene von [param place]; sichtbar aus Richtung +z.
func add_polygon(shape: PackedVector2Array, place: Transform3D, color: Color) -> void:
	var first: int = vertices.size()
	for point: Vector2 in shape:
		add_vertex(place * Vector3(point.x, point.y, 0.0), place.basis.z.normalized(), point, color)
	var triangles: PackedInt32Array = Polygons.triangulate(shape)
	for index: int in range(0, triangles.size(), 3):
		var a: int = triangles[index]
		var b: int = triangles[index + 1]
		var c: int = triangles[index + 2]
		# y zeigt nach oben: negatives Kreuzprodukt bedeutet im Uhrzeigersinn.
		if (shape[b] - shape[a]).cross(shape[c] - shape[a]) < 0.0:
			add_triangle(first + a, first + b, first + c)
		else:
			add_triangle(first + a, first + c, first + b)
