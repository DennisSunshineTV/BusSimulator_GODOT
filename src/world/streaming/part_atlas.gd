class_name PartAtlas
extends RefCounted
## Alle Bauteile einer Sammlung in einer Textur, damit eine Kachel sie je Material mit einem
## einzigen Zeichenaufruf darstellt.
##
## Ein [MultiMesh] vervielfältigt nur ein Mesh. Deshalb besteht dieses aus namenlosen Dreiecken,
## deren Eckpunkte sich der Vertexshader aus der Textur holt (parts.gdshaderinc). Jedes Teil
## zerfällt dafür in Splitter gleich vieler Dreiecke. Ein Exemplar des MultiMesh zeigt einen
## Splitter; dessen Nummer steht im letzten Wert des Exemplars.
##
## Teile gibt es in zwei Formen: genau für die Nähe, schlicht für die Ferne und die Spiegel.
## [PartSorter] verteilt sie auf Zeichenaufrufe.

## Was ein Teil an Aufwand wert ist.
enum Role {
	SOLID,
	## Liegt flach an und wirft keinen Schatten.
	FLAT,
	## Kleinteil: nur in der Nähe und ohne Schatten.
	FINE,
}
## Reichweite einer Form; WHOLE gilt in jeder Entfernung.
enum Form { WHOLE, NEAR, FAR }

## Bis hierhin stehen die genauen Formen.
const NEAR_RANGE: float = 90.0
## Genaue Schatten zeichnen sich nur in unmittelbarer Umgebung ab.
const SHADOW_RANGE: float = 35.0
## Um so viel früher beginnen die schlichten Formen, damit zusammengefasste Stücke keine Lücke
## lassen.
const OVERLAP: float = 5.0
const _SHADOW_SHADER: Shader = preload("res://src/world/streaming/parts_shadow.gdshader")
## Bildpunkte je Zeile; ein Vielfaches der Bildpunkte eines Eckpunkts.
const _WIDTH: int = 2016

## Dreiecksmeshes nach Eckenzahl.
static var _meshes: Dictionary[int, ArrayMesh] = {}
static var _mutex: Mutex = Mutex.new()


## Splitter eines Teils in einem Material.
class Span:
	extends RefCounted
	var material: int
	var first: int
	var count: int


class Part:
	extends RefCounted
	var near: Array[Span] = []
	var far: Array[Span] = []
	var bounds: AABB
	var role: Role


## Ecken je Splitter.
var corners: int

var _data: PackedFloat32Array = []
var _parts: Array[Part] = []
var _sources: Array[ShaderMaterial] = []
## Materialien nach [enum Form] und Nummer; der letzte Eintrag jeder Form wirft den Schatten.
var _materials: Array[Array] = []


## Kleine Splitter verschwenden wenig an kleinen Teilen, große ergeben weniger Exemplare.
func _init(triangles: int = 24) -> void:
	corners = triangles * 3
	var shadow: ShaderMaterial = ShaderMaterial.new()
	shadow.shader = _SHADOW_SHADER
	for form: int in Form.size():
		_materials.append([_variant(shadow, form as Form, SHADOW_RANGE)] as Array[ShaderMaterial])


func size() -> int:
	return _parts.size()


func bounds_of(part: int) -> AABB:
	return _parts[part].bounds


func role_of(part: int) -> Role:
	return _parts[part].role


## Splitter eines Teils; ein ganzes Teil besteht aus seiner genauen Form.
func spans_of(part: int, form: Form) -> Array[Span]:
	return _parts[part].far if form == Form.FAR else _parts[part].near


## Nimmt ein Teil auf und liefert seine Nummer. Ohne eigene schlichte Form [param far] gilt die
## genaue in jeder Entfernung; Kleinteile gibt es nur in der Nähe.
func add(
	surfaces: Dictionary[ShaderMaterial, SurfaceBuilder], role: Role = Role.SOLID,
	far: Dictionary[ShaderMaterial, SurfaceBuilder] = {}
) -> int:
	var number: int = register(_append_all(surfaces), _bounds_around(surfaces), role)
	if role != Role.FINE and not far.is_empty():
		_parts[number].far = _append_all(far)
	return number


## Ein Teil, das nur in der Ferne vorkommt, etwa für mehrere Nachbarn auf einmal.
func add_far(surfaces: Dictionary[ShaderMaterial, SurfaceBuilder]) -> int:
	var number: int = register([], _bounds_around(surfaces))
	_parts[number].far = _append_all(surfaces)
	return number


## Lässt ein Teil nur in der Nähe gelten; die Ferne übernimmt ein anderes.
func end_early(part: int) -> void:
	_parts[part].far = []


func _append_all(surfaces: Dictionary[ShaderMaterial, SurfaceBuilder]) -> Array[Span]:
	var spans: Array[Span] = []
	for material: ShaderMaterial in surfaces:
		if not surfaces[material].is_empty():
			spans.append(append(material, PartCorners.encode(surfaces[material], corners)))
	return spans


static func _bounds_around(surfaces: Dictionary[ShaderMaterial, SurfaceBuilder]) -> AABB:
	var bounds: AABB = AABB()
	var is_first: bool = true
	for surface: SurfaceBuilder in surfaces.values():
		if not surface.is_empty():
			bounds = surface.bounds() if is_first else bounds.merge(surface.bounds())
			is_first = false
	return bounds


## Hängt Dreiecke aus [method PartCorners.encode] an.
func append(material: ShaderMaterial, values: PackedFloat32Array) -> Span:
	var span: Span = Span.new()
	span.material = _slot_of(material)
	span.first = floori(_data.size() / float(PartCorners.VALUES * corners))
	span.count = floori(values.size() / float(PartCorners.VALUES * corners))
	_data.append_array(values)
	return span


func register(spans: Array[Span], bounds: AABB, role: Role = Role.SOLID) -> int:
	var part: Part = Part.new()
	part.near = spans
	if role != Role.FINE:
		part.far = spans
	part.bounds = bounds
	part.role = role
	_parts.append(part)
	return _parts.size() - 1


func _slot_of(material: ShaderMaterial) -> int:
	var slot: int = _sources.find(material)
	if slot < 0:
		slot = _sources.size()
		_sources.append(material)
		for form: int in Form.size():
			_materials[form].insert(slot, _variant(material, form as Form))
	return slot


func _variant(source: ShaderMaterial, form: Form, reach: float = NEAR_RANGE) -> ShaderMaterial:
	var copy: ShaderMaterial = source.duplicate()
	copy.shader = variant_of(source.shader)
	copy.set_shader_parameter(&"part_corners", corners)
	copy.set_shader_parameter(&"part_reach", [0.0, reach, OVERLAP - reach][form])
	return copy


## Fassung eines Materials, die in dieser Sammlung zeichnet.
func material_for(source: ShaderMaterial, form: Form = Form.WHOLE) -> ShaderMaterial:
	return material_at(_sources.find(source), form)


func material_at(slot: int, form: Form) -> ShaderMaterial:
	return _materials[form][slot]


## Zeichnet den gemeinsamen Schatten aller Materialien, die am Umriss ihrer Teile nichts ändern.
func shadow_material(form: Form) -> ShaderMaterial:
	return _materials[form][-1]


func is_rigid(slot: int) -> bool:
	return _sources[slot].shader.code.contains("TAKE_RIGID_PART")


## Lädt die gesammelten Dreiecke hoch; danach nimmt die Sammlung nichts mehr auf.
func finish() -> void:
	var rows: int = maxi(1, ceili(_data.size() / 4.0 / _WIDTH))
	_data.resize(rows * _WIDTH * 4)
	var texture: ImageTexture = ImageTexture.create_from_image(
		Image.create_from_data(_WIDTH, rows, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	)
	_data.clear()
	for list: Array[ShaderMaterial] in _materials:
		for material: ShaderMaterial in list:
			material.set_shader_parameter(&"part_data", texture)


## Namenlose Dreiecke eines Splitters; Orte und Farben setzt der Shader ein.
func mesh() -> ArrayMesh:
	_mutex.lock()
	if not _meshes.has(corners):
		var places: PackedVector3Array = []
		places.resize(corners)
		var normals: PackedVector3Array = []
		normals.resize(corners)
		normals.fill(Vector3.UP)
		var tangents: PackedFloat32Array = []
		for _corner: int in corners:
			tangents.append_array([1.0, 0.0, 0.0, 1.0])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = places
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		var created: ArrayMesh = ArrayMesh.new()
		created.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_meshes[corners] = created
	_mutex.unlock()
	return _meshes[corners]


## Fassung eines Shaders, die ihre Eckpunkte aus der Textur holt.
static func variant_of(shader: Shader) -> Shader:
	assert(is_part_shader(shader), "%s kennt keine Bauteile" % shader.resource_path)
	return ShaderVariant.of(shader, ShaderVariant.PARTS)


static func is_part_shader(shader: Shader) -> bool:
	return shader.code.contains("_PART\n") or shader.code.contains("load_part")
