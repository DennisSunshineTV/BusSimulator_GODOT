class_name TreeImageBaker
extends RefCounted
## Fotografiert Bäume aus acht Richtungen für die Ansicht aus der Ferne.
##
## Ein Bild hat 4 × 4 Felder: oben acht Ansichten belaubt, darunter acht unbelaubt.
## Arbeitet mit der Bildausgabe und braucht deshalb den Hauptthread und einige Bilder Zeit.

const RESOLUTION: int = 1024
const _GRID: int = 4
const _VIEWS: int = 8
## Freier Rand unter dem Stammfuß, wie in tree_image.gdshader.
const _FOOT: float = 0.02
const _SHADER: Shader = preload("res://src/world/vegetation/tree_bake.gdshader")


## Ein aufzunehmender Baum.
class Subject:
	extends RefCounted
	var mesh: ArrayMesh
	## Kantenlänge des Bildausschnitts in Metern.
	var size: float
	var bark: ORMMaterial3D
	var leaves: ORMMaterial3D
	## Unbelaubter Zweig, bei immergrünen Arten derselbe.
	var twigs: ORMMaterial3D


## Passender Ausschnitt, der den ganzen Baum in jeder Richtung zeigt.
static func size_of(mesh: ArrayMesh) -> float:
	var bounds: AABB = mesh.get_aabb()
	var width: float = 0.0
	for corner: int in 8:
		var place: Vector3 = bounds.get_endpoint(corner)
		width = maxf(width, maxf(absf(place.x), absf(place.z)))
	return maxf(bounds.end.y, width * 2.0) * 1.05


## Farbe (mit Deckung) und Normalen des Baums, je ein quadratisches Bild.
static func bake(subject: Subject, tree: SceneTree) -> Array[Image]:
	var viewports: Array[SubViewport] = []
	for shows_normal: bool in [false, true] as Array[bool]:
		var viewport: SubViewport = _create_studio(subject, shows_normal)
		tree.root.add_child(viewport)
		viewports.append(viewport)
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var images: Array[Image] = []
	for viewport: SubViewport in viewports:
		var image: Image = viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		images.append(image)
		viewport.queue_free()
	return images


static func _create_studio(subject: Subject, shows_normal: bool) -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(RESOLUTION, RESOLUTION)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_8X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = _GRID
	camera.position = Vector3(0.0, 0.0, 10.0)
	camera.far = 20.0
	viewport.add_child(camera)
	var bark: ShaderMaterial = _material(subject.bark, false, shows_normal)
	var green: ShaderMaterial = _material(subject.leaves, true, shows_normal)
	var bare: ShaderMaterial = _material(subject.twigs, true, shows_normal)
	for cell: int in _VIEWS * 2:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = subject.mesh
		node.set_surface_override_material(0, bark)
		node.set_surface_override_material(1, green if cell < _VIEWS else bare)
		var turn: Basis = Basis(Vector3.UP, -TAU * (cell % _VIEWS) / _VIEWS)
		node.transform = Transform3D(
			turn.scaled(Vector3.ONE / subject.size),
			Vector3(
				cell % _GRID + 0.5 - _GRID * 0.5,
				_GRID * 0.5 - floorf(cell / float(_GRID)) - 1.0 + _FOOT, 0.0
			)
		)
		viewport.add_child(node)
	for material: ShaderMaterial in [bark, green, bare] as Array[ShaderMaterial]:
		material.set_shader_parameter(&"lowest", -subject.size * _FOOT * 0.8)
	return viewport


static func _material(source: ORMMaterial3D, is_leaf: bool, shows_normal: bool) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _SHADER
	material.set_shader_parameter(&"albedo_map", source.albedo_texture)
	material.set_shader_parameter(&"normal_map", source.normal_texture)
	material.set_shader_parameter(&"orm_map", source.orm_texture)
	material.set_shader_parameter(&"is_leaf", is_leaf)
	material.set_shader_parameter(&"shows_normal", shows_normal)
	return material
