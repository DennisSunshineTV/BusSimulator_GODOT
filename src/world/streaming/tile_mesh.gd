class_name TileMesh
extends RefCounted
## Oberflächen einer Kachel, getrennt nach Schattenwurf. Jede Oberfläche kostet je Schattenkarte
## einen Zeichenaufruf; was flach liegt oder durchsichtig ist, spart ihn. Feinheiten stehen für
## sich, damit sie nur in der Nähe gezeichnet werden.

## Bis hierhin sind Feinheiten zu sehen. In den Spiegeln fehlen sie.
const NEAR_RANGE: float = 60.0

var _raised: ArrayMesh = ArrayMesh.new()
var _flat: ArrayMesh = ArrayMesh.new()
var _near: Array[ArrayMesh] = []


func add_raised(surface: SurfaceBuilder, material: Material, with_tangents: bool = false) -> void:
	surface.append_to(_raised, material, with_tangents)


func add_flat(surface: SurfaceBuilder, material: Material, with_tangents: bool = false) -> void:
	surface.append_to(_flat, material, with_tangents)


## Feinheiten eines Teilstücks der Kachel; sie werfen keinen Schatten.
func add_near(surfaces: Dictionary[ShaderMaterial, SurfaceBuilder]) -> void:
	var mesh: ArrayMesh = ArrayMesh.new()
	for material: ShaderMaterial in surfaces:
		surfaces[material].append_to(mesh, material)
	if mesh.get_surface_count() > 0:
		_near.append(mesh)


func is_empty() -> bool:
	return _raised.get_surface_count() + _flat.get_surface_count() + _near.size() == 0


## Knoten für die Kachel; läuft im Hauptthread.
func instantiate(gi_mode: GeometryInstance3D.GIMode = GeometryInstance3D.GI_MODE_DISABLED) -> Node3D:
	var root: Node3D = Node3D.new()
	for mesh: ArrayMesh in [_raised, _flat] as Array[ArrayMesh]:
		if mesh.get_surface_count() > 0:
			_add_node(root, mesh, gi_mode, mesh == _raised)
	for mesh: ArrayMesh in _near:
		var node: MeshInstance3D = _add_node(root, mesh, GeometryInstance3D.GI_MODE_DISABLED, false)
		node.layers = RenderLayers.DETAIL
		# Gemessen wird bis zur Mitte des Teilstücks.
		node.visibility_range_end = NEAR_RANGE + mesh.get_aabb().size.length() * 0.5
	return root


static func _add_node(
	root: Node3D, mesh: ArrayMesh, gi_mode: GeometryInstance3D.GIMode, has_shadow: bool
) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.gi_mode = gi_mode
	if not has_shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return node
