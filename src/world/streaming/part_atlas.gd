class_name PartAtlas
extends RefCounted
## Alle Bauteile einer Sammlung in einer Textur, damit eine Kachel sie je Material mit einem
## einzigen Zeichenaufruf darstellt.
##
## Ein [MultiMesh] vervielfältigt nur ein Mesh. Deshalb besteht dieses aus namenlosen Dreiecken,
## deren Eckpunkte sich der Vertexshader aus der Textur holt (parts.gdshaderinc). Jedes Teil
## zerfällt dafür in Splitter gleich vieler Dreiecke. Ein Exemplar des MultiMesh zeigt einen
## Splitter; dessen Nummer steht im letzten Wert des Exemplars.

## Was ein Teil an Aufwand wert ist.
enum Role {
	SOLID,
	## Liegt flach an und wirft keinen Schatten.
	FLAT,
	## Kleinteil: nur in der Nähe und ohne Schatten.
	FINE,
}

## So weit sind Kleinteile zu sehen.
const FINE_RANGE: float = 90.0
## Kleinteile werden je Kachel in so viele Stücke je Achse geteilt.
const _FINE_CELLS: int = 2
## Bildpunkte je Zeile; ein Vielfaches der Bildpunkte eines Eckpunkts.
const _WIDTH: int = 2016

## Dreiecksmeshes nach Eckenzahl.
static var _meshes: Dictionary[int, ArrayMesh] = {}
static var _shaders: Dictionary[Shader, Shader] = {}
static var _mutex: Mutex = Mutex.new()


## Splitter eines Teils in einem Material.
class Span:
	extends RefCounted
	var material: int
	var first: int
	var count: int


## Fertiger Zeichenaufruf einer Kachel.
class Batch:
	extends RefCounted
	var role: Role
	var material: ShaderMaterial
	var instances: MultiMesh


## Ecken je Splitter.
var corners: int

var _data: PackedFloat32Array = []
var _parts: Array[Array] = []
var _bounds: Array[AABB] = []
var _roles: Array[Role] = []
var _sources: Array[ShaderMaterial] = []
var _materials: Array[ShaderMaterial] = []
var _fine_materials: Array[ShaderMaterial] = []


## Kleine Splitter verschwenden wenig an kleinen Teilen, große ergeben weniger Exemplare.
func _init(triangles: int = 24) -> void:
	corners = triangles * 3


func size() -> int:
	return _parts.size()


func bounds_of(part: int) -> AABB:
	return _bounds[part]


## Nimmt ein Teil auf und liefert seine Nummer.
func add(
	surfaces: Dictionary[ShaderMaterial, SurfaceBuilder], role: Role = Role.SOLID,
	with_tangents: bool = false
) -> int:
	var spans: Array[Span] = []
	var bounds: AABB = AABB()
	for material: ShaderMaterial in surfaces:
		var surface: SurfaceBuilder = surfaces[material]
		if surface.is_empty():
			continue
		spans.append(append(material, PartCorners.encode(surface, corners, with_tangents)))
		var extent: AABB = surface.bounds()
		bounds = extent if spans.size() == 1 else bounds.merge(extent)
	return register(spans, bounds, role)


## Hängt Dreiecke aus [method PartCorners.encode] an.
func append(material: ShaderMaterial, values: PackedFloat32Array) -> Span:
	var span: Span = Span.new()
	span.material = _slot_of(material)
	span.first = floori(_data.size() / float(PartCorners.VALUES * corners))
	span.count = floori(values.size() / float(PartCorners.VALUES * corners))
	_data.append_array(values)
	return span


func register(spans: Array[Span], bounds: AABB, role: Role = Role.SOLID) -> int:
	_parts.append(spans)
	_bounds.append(bounds)
	_roles.append(role)
	return _parts.size() - 1


func _slot_of(material: ShaderMaterial) -> int:
	var slot: int = _sources.find(material)
	if slot < 0:
		slot = _sources.size()
		_sources.append(material)
		for list: Array[ShaderMaterial] in [_materials, _fine_materials] as Array[Array]:
			var copy: ShaderMaterial = material.duplicate()
			copy.shader = variant_of(material.shader)
			copy.set_shader_parameter(&"part_corners", corners)
			list.append(copy)
		_fine_materials[slot].set_shader_parameter(&"part_reach", FINE_RANGE)
	return slot


## Fassung eines Materials, die in dieser Sammlung zeichnet.
func material_for(source: ShaderMaterial) -> ShaderMaterial:
	return _materials[_sources.find(source)]


## Lädt die gesammelten Dreiecke hoch; danach nimmt die Sammlung nichts mehr auf.
func finish() -> void:
	var rows: int = maxi(1, ceili(_data.size() / 4.0 / _WIDTH))
	_data.resize(rows * _WIDTH * 4)
	var texture: ImageTexture = ImageTexture.create_from_image(
		Image.create_from_data(_WIDTH, rows, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	)
	_data.clear()
	for material: ShaderMaterial in _materials + _fine_materials:
		material.set_shader_parameter(&"part_data", texture)


## Zeichenaufrufe für die Exemplare in [param placed] (Teil → Werte wie in [PartBatches]).
## [param with_colors]: Die freien Werte sind eine Farbe, sonst reicht der Shader sie durch.
func collect(placed: Dictionary[int, PackedFloat32Array], with_colors: bool = true) -> Array[Batch]:
	var result: Array[Batch] = []
	if placed.is_empty():
		return result
	# Kleinteile liegen je Teilstück in eigenen Gruppen, alles andere in einer je Aufgabe.
	var groups: Array[Dictionary] = []
	for _group: int in Role.size() - 1 + _FINE_CELLS * _FINE_CELLS:
		groups.append({} as Dictionary[int, PackedFloat32Array])
	for part: int in placed:
		if _roles[part] == Role.FINE:
			_split(placed[part], part, groups)
		else:
			groups[_roles[part]][part] = placed[part]
	for index: int in groups.size():
		var role: Role = mini(index, Role.FINE) as Role
		_collect_group(result, groups[index] as Dictionary[int, PackedFloat32Array], role, with_colors)
	return result


func _split(values: PackedFloat32Array, part: int, groups: Array[Dictionary]) -> void:
	const CELL: float = WorldStreamer.TILE_SIZE / _FINE_CELLS
	for at: int in range(0, values.size(), PartBatches.STRIDE):
		var column: int = clampi(floori(values[at + 3] / CELL), 0, _FINE_CELLS - 1)
		var row: int = clampi(floori(values[at + 11] / CELL), 0, _FINE_CELLS - 1)
		var group: Dictionary[int, PackedFloat32Array] = groups[Role.FINE + row * _FINE_CELLS + column]
		if not group.has(part):
			group[part] = PackedFloat32Array()
		group[part].append_array(values.slice(at, at + PartBatches.STRIDE))


func _collect_group(
	result: Array[Batch], placed: Dictionary[int, PackedFloat32Array], role: Role, with_colors: bool
) -> void:
	if placed.is_empty():
		return
	var buffers: Dictionary[int, PackedFloat32Array] = {}
	for part: int in placed:
		var source: PackedFloat32Array = placed[part]
		for span: Span in _parts[part] as Array[Span]:
			var target: PackedFloat32Array = buffers.get(span.material, PackedFloat32Array())
			target.append_array(expand(source, span))
			buffers[span.material] = target
	var bounds: AABB = _bounds_of(placed)
	for slot: int in buffers:
		var batch: Batch = Batch.new()
		batch.role = role
		batch.material = _fine_materials[slot] if role == Role.FINE else _materials[slot]
		batch.instances = NearInstances.create_multimesh(_mesh_with(corners), with_colors)
		batch.instances.custom_aabb = bounds
		batch.instances.instance_count = floori(buffers[slot].size() / float(PartBatches.STRIDE))
		batch.instances.buffer = buffers[slot]
		result.append(batch)


## Jedes Exemplar in [param source] einmal je Splitter, mit dessen Nummer im letzten Wert.
static func expand(source: PackedFloat32Array, span: Span) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for splinter: int in range(span.first, span.first + span.count):
		for last: int in range(PartBatches.STRIDE - 1, source.size(), PartBatches.STRIDE):
			source[last] = splinter
		result.append_array(source)
	return result


## Umfasst alle Exemplare; Drehung und Dehnung werden großzügig abgeschätzt.
func _bounds_of(placed: Dictionary[int, PackedFloat32Array]) -> AABB:
	var low: Vector3 = Vector3.INF
	var high: Vector3 = -Vector3.INF
	for part: int in placed:
		var extent: AABB = _bounds[part]
		var reach: float = maxf(extent.position.length(), extent.end.length())
		var values: PackedFloat32Array = placed[part]
		for at: int in range(0, values.size(), PartBatches.STRIDE):
			var stretch: float = 0.0
			for value: int in 11:
				if value % 4 < 3:
					stretch = maxf(stretch, absf(values[at + value]))
			var margin: Vector3 = Vector3.ONE * reach * stretch * 1.5
			var foot: Vector3 = Vector3(values[at + 3], values[at + 7], values[at + 11])
			low = low.min(foot - margin)
			high = high.max(foot + margin)
	return AABB(low, high - low)


## Hängt die Zeichenaufrufe als Knoten an die Kachel.
static func add_nodes(parent: Node3D, batches: Array[Batch]) -> void:
	for batch: Batch in batches:
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = batch.instances
		node.material_override = batch.material
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if batch.role != Role.SOLID:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if batch.role == Role.FINE:
			# Gemessen wird bis zur Mitte des Teilstücks.
			node.visibility_range_end = FINE_RANGE + batch.instances.custom_aabb.size.length() * 0.5
		parent.add_child(node)


## Namenlose Dreiecke; Orte und Farben setzt der Shader ein.
static func _mesh_with(corner_count: int) -> ArrayMesh:
	_mutex.lock()
	if not _meshes.has(corner_count):
		var places: PackedVector3Array = []
		places.resize(corner_count)
		var normals: PackedVector3Array = []
		normals.resize(corner_count)
		normals.fill(Vector3.UP)
		var tangents: PackedFloat32Array = []
		for _corner: int in corner_count:
			tangents.append_array([1.0, 0.0, 0.0, 1.0])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_meshes[corner_count] = mesh
	_mutex.unlock()
	return _meshes[corner_count]


## Fassung eines Shaders, die ihre Eckpunkte aus der Textur holt.
static func variant_of(shader: Shader) -> Shader:
	const HEAD: String = "shader_type spatial;"
	assert(is_part_shader(shader), "%s kennt keine Bauteile" % shader.resource_path)
	_mutex.lock()
	if not _shaders.has(shader):
		var variant: Shader = Shader.new()
		variant.code = shader.code.replace(HEAD, HEAD + "\n#define FROM_PARTS")
		_shaders[shader] = variant
	_mutex.unlock()
	return _shaders[shader]


static func is_part_shader(shader: Shader) -> bool:
	return shader.code.contains("TAKE_PART") or shader.code.contains("load_part")
