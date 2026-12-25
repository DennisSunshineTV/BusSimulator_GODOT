class_name BusMirror
extends Node3D
## Außen- oder Innenspiegel mit echtem Spiegelbild: Eine zweite Kamera blickt vom gespiegelten Auge
## des Fahrers durch die Spiegelfläche.

## Wölbung des Glases: so viel größer ist das Bild als bei einem ebenen Spiegel.
const CONVEX: float = 2.3
const SLIGHTLY_CONVEX: float = 1.8
## Kleinste Auflösung eines Spiegels im Verhältnis zum Außenspiegel.
const _MINIMUM_SHARE: float = 0.45
## Gröbere Meshes als im Hauptbild, passend zum kleinen Bild.
const _LOD_THRESHOLD: float = 4.0
const _ALWAYS_SEEN: int = (
	RenderLayers.WORLD | RenderLayers.CAB | RenderLayers.MIRROR | RenderLayers.DISTANT_SHADOW
)
const _SHADER: Shader = preload("res://src/vehicle/model/mirror.gdshader")

var is_active: bool = false
## Ob auch die Innenräume hinter dem Fahrerplatz zu sehen sind.
var shows_interior: bool = true:
	set(value):
		shows_interior = value
		_camera.cull_mask = _ALWAYS_SEEN | (RenderLayers.INTERIOR if value else 0)

var _size: Vector2
var _viewport: SubViewport = SubViewport.new()
var _camera: Camera3D = Camera3D.new()
var _glass: MeshInstance3D = MeshInstance3D.new()
var _material: ShaderMaterial = ShaderMaterial.new()


## [param place] ist die Glasfläche, [param eye] das Auge des Fahrers, beides lokal zum Wagenteil.
func setup(place: Transform3D, size: Vector2, convexity: float, eye: Vector3) -> void:
	transform = place
	_size = size
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size
	_material.set_shader_parameter(&"size", size)
	_material.shader = _SHADER
	quad.material = _material
	_glass.mesh = quad
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glass.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_glass)

	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.positional_shadow_atlas_size = 0
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.mesh_lod_threshold = _LOD_THRESHOLD
	# Unverfälschte Lichtwerte; Tonwerte passt erst das Hauptbild an.
	_viewport.use_hdr_2d = true
	add_child(_viewport)
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_viewport.add_child(_camera)
	var seen: Vector3 = transform.affine_inverse() * eye
	# Gespiegeltes Auge hinter dem Glas, Blick senkrecht durch die Spiegelebene.
	_camera.set_meta(&"place", Transform3D(Basis(Vector3.UP, PI), Vector3(seen.x, seen.y, -seen.z)))
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.set_frustum(
		size.y * convexity, Vector2(seen.x, -seen.y), seen.z, 900.0
	)
	_material.set_shader_parameter(&"image", _viewport.get_texture())


## Setzt Bildhöhe und Umgebung; 0 schaltet das Spiegelbild ab.
func configure(height: int, environment: Environment) -> void:
	is_active = height > 0
	_material.set_shader_parameter(&"has_image", is_active)
	if is_active:
		var share: float = maxf(_size.y / MirrorMesher.SIZE.y, _MINIMUM_SHARE)
		_viewport.size = Vector2i(Vector2(_size.aspect(), 1.0) * height * share)
		_camera.environment = environment
	else:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Zeichnet das Spiegelbild einmal neu. [param body] ist die sichtbare Lage des Wagenteils.
func render(body: Transform3D) -> void:
	if not is_active:
		return
	var place: Transform3D = _camera.get_meta(&"place")
	_camera.global_transform = body * transform * place
	_camera.make_current()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
