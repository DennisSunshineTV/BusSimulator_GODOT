class_name Goods
extends RefCounted
## Waren in den Regalen: wenige Grundformen, tausendfach als Instanzen gezeichnet.

enum Form { BOX, BOTTLE, CAN, LOAF, BALL, BAG, GARMENT, CRATE, BOOK }

## Werte je Instanz: Lage (12), Farbe (4), Aufdruck (4).
const STRIDE: int = 20

static var _meshes: Dictionary[Form, ArrayMesh] = {}

var buffers: Dictionary[Form, PackedFloat32Array] = {}


## Setzt eine Ware; [param size] sind ihre Maße, der Ursprung liegt unten in der Mitte.
func add(form: Form, at: Transform3D, size: Vector3, color: Color, accent: Color, print_seed: float) -> void:
	if not buffers.has(form):
		buffers[form] = PackedFloat32Array()
	var x: Vector3 = at.basis.x * size.x
	var y: Vector3 = at.basis.y * size.y
	var z: Vector3 = at.basis.z * size.z
	var o: Vector3 = at.origin
	buffers[form].append_array([
		x.x, y.x, z.x, o.x, x.y, y.y, z.y, o.y, x.z, y.z, z.z, o.z,
		color.r, color.g, color.b, 1.0, accent.r, accent.g, accent.b, print_seed,
	])


func count() -> int:
	var result: int = 0
	for form: Form in buffers:
		result += floori(buffers[form].size() / float(STRIDE))
	return result


## Knoten je Form; gehört in den Hauptthread.
func instantiate(material: Material) -> Array[MultiMeshInstance3D]:
	var result: Array[MultiMeshInstance3D] = []
	for form: Form in buffers:
		var many: MultiMesh = MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.use_custom_data = true
		many.mesh = mesh_of(form)
		many.instance_count = floori(buffers[form].size() / float(STRIDE))
		many.buffer = buffers[form]
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.name = "Goods%d" % form
		node.multimesh = many
		node.material_override = material
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		result.append(node)
	return result


## Grundform mit Kantenlänge 1. UV2.x ist 1 auf Flächen mit Aufdruck.
static func mesh_of(form: Form) -> ArrayMesh:
	if not _meshes.has(form):
		var builder: SurfaceBuilder = SurfaceBuilder.new()
		_shape(builder, form)
		builder.second_uvs.resize(builder.vertices.size())
		for index: int in builder.vertices.size():
			var is_side: bool = absf(builder.normals[index].y) < 0.5
			builder.second_uvs[index] = Vector2(1.0 if is_side and form in [
				Form.BOX, Form.BOTTLE, Form.CAN, Form.BAG, Form.BOOK, Form.CRATE
			] else 0.0, form)
		var mesh: ArrayMesh = ArrayMesh.new()
		builder.append_to(mesh, null)
		_meshes[form] = mesh
	return _meshes[form]


static func _shape(builder: SurfaceBuilder, form: Form) -> void:
	var upright: Transform3D = Transform3D.IDENTITY
	match form:
		Form.BOX, Form.CRATE, Form.BOOK:
			_unit_box(builder)
		Form.BAG:
			# Oben zusammengedrückt wie eine Tüte.
			_unit_box(builder)
			for index: int in builder.vertices.size():
				if builder.vertices[index].y > 0.5:
					builder.vertices[index].z *= 0.25
		Form.BOTTLE:
			ShapeKit.lathe(builder, upright, [
				Vector2(0.0, 1.0), Vector2(0.17, 1.0), Vector2(0.17, 0.9), Vector2(0.2, 0.74), Vector2(0.46, 0.58),
				Vector2(0.5, 0.5), Vector2(0.5, 0.03), Vector2(0.44, 0.0),
			], 9, Color.WHITE)
			_wrap_label(builder)
		Form.CAN:
			ShapeKit.lathe(builder, upright, [
				Vector2(0.0, 1.0), Vector2(0.46, 1.0), Vector2(0.5, 0.97), Vector2(0.5, 0.03), Vector2(0.46, 0.0),
			], 10, Color.WHITE)
			_wrap_label(builder)
		Form.LOAF:
			_dome(builder, 0.9)
		Form.BALL:
			ShapeKit.lathe(builder, upright, [
				Vector2(0.0, 0.96), Vector2(0.22, 0.97), Vector2(0.42, 0.8), Vector2(0.5, 0.52), Vector2(0.42, 0.2),
				Vector2(0.2, 0.02), Vector2(0.0, 0.0),
			], 8, Color.WHITE)
		Form.GARMENT:
			_garment(builder)


static func _unit_box(builder: SurfaceBuilder) -> void:
	builder.add_box(Vector3(0.0, 0.5, 0.0), Basis.from_scale(Vector3.ONE * 0.5), Color.WHITE, SurfaceBuilder.BELOW)
	for index: int in builder.vertices.size():
		var place: Vector3 = builder.vertices[index]
		var across: float = place.x if absf(builder.normals[index].z) > 0.5 else place.z
		builder.uvs[index] = Vector2(across + 0.5, place.y)


static func _wrap_label(builder: SurfaceBuilder) -> void:
	for index: int in builder.vertices.size():
		var place: Vector3 = builder.vertices[index]
		builder.uvs[index] = Vector2(atan2(place.x, place.z) / PI + 0.5, place.y)


## Länglicher Laib mit runder Kruste.
static func _dome(builder: SurfaceBuilder, roundness: float) -> void:
	const RINGS: int = 5
	const SIDES: int = 10
	for ring: int in RINGS + 1:
		var rise: float = PI * 0.5 * ring / RINGS
		for side: int in SIDES + 1:
			var angle: float = TAU * side / SIDES
			var flat: float = pow(cos(rise), roundness)
			var normal: Vector3 = Vector3(cos(angle) * cos(rise), sin(rise), sin(angle) * cos(rise)).normalized()
			builder.add_vertex(
				Vector3(cos(angle) * flat * 0.5, sin(rise), sin(angle) * flat * 0.5), normal,
				Vector2(side / float(SIDES), sin(rise))
			)
	for ring: int in RINGS:
		for side: int in SIDES:
			var a: int = ring * (SIDES + 1) + side
			var b: int = a + SIDES + 1
			builder.add_triangle(a, a + 1, b + 1)
			builder.add_triangle(a, b + 1, b)


## Oberteil auf dem Bügel, von der Seite in die Stange gehängt; zu sehen ist vor allem die Kante.
static func _garment(builder: SurfaceBuilder) -> void:
	var outline: PackedVector2Array = [
		Vector2(-0.1, 1.0), Vector2(0.1, 1.0), Vector2(0.5, 0.84), Vector2(0.47, 0.36), Vector2(0.36, 0.38),
		Vector2(0.36, 0.0), Vector2(-0.36, 0.0), Vector2(-0.36, 0.38), Vector2(-0.47, 0.36), Vector2(-0.5, 0.84),
	]
	builder.add_polygon(outline, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.5)), Color.WHITE)
	builder.add_polygon(outline, Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -0.5)), Color.WHITE)
	for index: int in outline.size():
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index + 1) % outline.size()]
		builder.add_quad(
			Vector3(a.x, a.y, 0.5), Vector3(a.x, a.y, -0.5), Vector3(b.x, b.y, -0.5), Vector3(b.x, b.y, 0.5),
			Rect2(0.0, 0.0, 1.0, 1.0)
		)
