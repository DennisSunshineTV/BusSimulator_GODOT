class_name BusBellows
extends Node3D
## Gelenk zwischen zwei Wagenteilen: Faltenbalg außen und innen sowie die Drehscheibe.
## Hängt am vorderen Wagenteil.

const _SHADER: Shader = preload("res://src/vehicle/model/bellows.gdshader")
const _FOLDS: int = 11
const _STEPS_PER_FOLD: int = 6
const _DISC_RADIUS: float = 1.08

var _outer: ShaderMaterial
var _inner: ShaderMaterial
var _rear_portal: Vector3


func setup(front: BodyPlan, rear: BodyPlan, materials: BusMaterials) -> void:
	var spec: BusSpec = front.spec
	position.z = front.z(front.segment.back)
	_rear_portal = Vector3(0.0, 0.0, rear.z(rear.segment.front))
	_outer = _add_skin(_loop(1.21, 0.4, front.shape.roof - 0.05, 0.22), 0.06, 0.75)
	_inner = _add_skin(
		_loop(1.02, spec.floor_height, BodyMesher.PORTAL_TOP, 0.12), -0.045, 0.35
	)
	var joint: float = rear.segment.joint_station - front.segment.back
	var disc: MeshInstance3D = MeshInstance3D.new()
	var parts: PartSet = PartSet.new()
	ShapeKit.lathe(
		parts.on(PartSet.FLOOR), Transform3D(Basis.IDENTITY, Vector3(0.0, spec.floor_height, joint)),
		[Vector2(0.0, 0.004), Vector2(_DISC_RADIUS - 0.03, 0.004), Vector2(_DISC_RADIUS, -0.004)], 48,
		Color(0.24, 0.255, 0.28)
	)
	ShapeKit.lathe(
		parts.on(PartSet.STEEL), Transform3D(Basis.IDENTITY, Vector3(0.0, spec.floor_height + 0.002, joint)),
		[Vector2(_DISC_RADIUS - 0.09, 0.004), Vector2(_DISC_RADIUS - 0.055, 0.004)], 48, Color(0.6, 0.61, 0.62)
	)
	disc.mesh = parts.to_mesh(materials)
	add_child(disc)


## Setzt den Balg zwischen die aktuellen Lagen beider Wagenteile (im selben Raum).
func update(front: Transform3D, rear: Transform3D) -> void:
	var frame: Transform3D = (front * transform).affine_inverse() * rear * Transform3D(
		Basis.IDENTITY, _rear_portal
	)
	_outer.set_shader_parameter(&"rear_frame", Projection(frame))
	_inner.set_shader_parameter(&"rear_frame", Projection(frame))


## Gerundetes Rechteck: Punkte und Normalen nach außen.
func _loop(half: float, low: float, high: float, radius: float) -> Array[PackedVector2Array]:
	var points: PackedVector2Array = []
	var normals: PackedVector2Array = []
	var centers: PackedVector2Array = [
		Vector2(half - radius, high - radius), Vector2(-half + radius, high - radius),
		Vector2(-half + radius, low + radius), Vector2(half - radius, low + radius),
	]
	for corner: int in 4:
		for step: int in 7:
			var direction: Vector2 = Vector2.from_angle((corner + step / 6.0) * PI * 0.5)
			points.append(centers[corner] + direction * radius)
			normals.append(direction)
	points.append(points[0])
	normals.append(normals[0])
	return [points, normals]


func _add_skin(loop: Array[PackedVector2Array], fold_depth: float, openness: float) -> ShaderMaterial:
	var rows: int = _FOLDS * _STEPS_PER_FOLD + 1
	var columns: int = loop[0].size()
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var shares: PackedVector2Array = []
	var indices: PackedInt32Array = []
	for row: int in rows:
		for column: int in columns:
			vertices.append(Vector3(loop[0][column].x, loop[0][column].y, 0.0))
			normals.append(Vector3(loop[1][column].x, loop[1][column].y, 0.0))
			shares.append(Vector2(row / float(rows - 1), 0.0))
			if row > 0 and column > 0:
				var at: int = row * columns + column
				indices.append_array([
					at - columns - 1, at - columns, at, at - columns - 1, at, at - 1,
				])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = shares
	arrays[Mesh.ARRAY_INDEX] = indices
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _SHADER
	material.set_shader_parameter(&"folds", float(_FOLDS))
	material.set_shader_parameter(&"fold_depth", fold_depth)
	material.set_shader_parameter(&"openness", openness)
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	# Der Shader verformt weit über die flache Vorlage hinaus.
	mesh.custom_aabb = AABB(Vector3(-2.0, 0.0, -1.0), Vector3(4.0, 3.5, 4.0))
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return material
