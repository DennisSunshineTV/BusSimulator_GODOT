class_name MergedLayer
extends TileLayer
## Fasst mehrere Kacheln einer fernen Ebene zu einem Stück zusammen. Jedes Mesh kostet einen
## Zeichenaufruf, so wenig auch darin zu sehen ist; einzeln wären es mehrere Hundert.
##
## Steht an einer Kachel schon die feinere Ebene, klappt der Shader ihre Dreiecke zu einem Punkt
## zusammen (siehe merged.gdshaderinc).

var _source: TileLayer
var _area: Rect2
var _has_shadow: bool
## Fassungen der Materialien, die einzelne Kacheln ausblenden können.
var _variants: Dictionary[ShaderMaterial, ShaderMaterial] = {}
var _mutex: Mutex = Mutex.new()


## [param source] liefert die Kacheln über [method TileLayer.extend], [param area] begrenzt die Welt.
## [param p_span] zählt die Kacheln je Achse, höchstens vier.
func _init(source: TileLayer, area: Rect2, p_span: int, has_shadow: bool = false) -> void:
	assert(p_span <= 4, "Das Bitmuster fasst 16 Kacheln")
	_source = source
	_area = area
	_has_shadow = has_shadow
	span = p_span
	radius = source.radius
	scales_with_quality = source.scales_with_quality
	priority_factor = source.priority_factor


func build(piece: Vector2i) -> Variant:
	var surfaces: Dictionary[ShaderMaterial, SurfaceBuilder] = {}
	var origin: Vector2 = rect_of(piece).position
	var tiles: Array[Vector2i] = tiles_of(piece)
	for number: int in tiles.size():
		if not _area.intersects(WorldStreamer.tile_rect(tiles[number])):
			continue
		_source.extend(surfaces, tiles[number], origin)
		for surface: SurfaceBuilder in surfaces.values():
			surface.assign_tile(number)
	var mesh: ArrayMesh = ArrayMesh.new()
	for material: ShaderMaterial in surfaces:
		surfaces[material].append_to(mesh, _merged(material))
	return mesh if mesh.get_surface_count() > 0 else null


## Das berechnete Umgebungslicht reicht nicht so weit hinaus.
func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = data
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if not _has_shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func cover(node: Node3D, covered: int) -> void:
	node.visible = covered != (1 << span * span) - 1
	(node as MeshInstance3D).set_instance_shader_parameter(&"covered_tiles", covered)


static func is_merged_shader(shader: Shader) -> bool:
	return shader.code.contains("TAKE_TILE\n")


func _merged(material: ShaderMaterial) -> ShaderMaterial:
	_mutex.lock()
	if not _variants.has(material):
		assert(is_merged_shader(material.shader), "%s kennt keine Stücke" % material.shader.resource_path)
		var made: ShaderMaterial = material.duplicate()
		made.shader = ShaderVariant.of(material.shader, ShaderVariant.MERGED)
		_variants[material] = made
	var variant: ShaderMaterial = _variants[material]
	_mutex.unlock()
	return variant
