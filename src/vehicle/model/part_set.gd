class_name PartSet
extends RefCounted
## Baugruppe eines Busses: je Material eine Oberfläche. Entsteht im Hintergrund.

const PAINT: StringName = &"paint"
const GLASS: StringName = &"glass"
## Klare Seitenscheibe des Fahrers und die Frontscheibe mit Wischern.
const WINDSCREEN: StringName = &"windscreen"
const WIPED_GLASS: StringName = &"wiped_glass"
const TRIM: StringName = &"trim"
const STEEL: StringName = &"steel"
const RUBBER: StringName = &"rubber"
const PLASTIC: StringName = &"plastic"
const FLOOR: StringName = &"floor"
const FABRIC: StringName = &"fabric"
const RAIL: StringName = &"rail"
const REFLECTOR: StringName = &"reflector"
const HEADLIGHT: StringName = &"headlight"
const DAYLIGHT: StringName = &"daylight"
const TAIL: StringName = &"tail"
const BRAKE: StringName = &"brake"
const REVERSE: StringName = &"reverse"
const INDICATOR_LEFT: StringName = &"indicator_left"
const INDICATOR_RIGHT: StringName = &"indicator_right"
const CEILING_LIGHT: StringName = &"ceiling_light"
const DISPLAY: StringName = &"display"
const CLUSTER: StringName = &"cluster"
const BUTTON: StringName = &"button"

## Darstellungsebene der Innenräume: Straßenlaternen ohne Schatten sparen sie aus, sonst
## schienen sie durch das Dach.
const INTERIOR_LAYER: int = 2

const _TRANSPARENT: Array[StringName] = [GLASS, WINDSCREEN, WIPED_GLASS]

var _surfaces: Dictionary[StringName, SurfaceBuilder] = {}


func on(material: StringName) -> SurfaceBuilder:
	if not _surfaces.has(material):
		_surfaces[material] = SurfaceBuilder.new()
	return _surfaces[material]


func is_empty() -> bool:
	return _surfaces.is_empty()


## Verschiebt alle Punkte, etwa auf einen Drehpunkt.
func move(by: Vector3) -> void:
	var shift: Transform3D = Transform3D(Basis.IDENTITY, by)
	for surface: SurfaceBuilder in _surfaces.values():
		surface.vertices = shift * surface.vertices


func triangle_count() -> int:
	var total: int = 0
	for surface: SurfaceBuilder in _surfaces.values():
		total += floori(surface.indices.size() / 3.0)
	return total


## Baut die Meshes; Glas getrennt, weil es keinen Schatten wirft.
func instantiate(
	materials: BusMaterials, casts_shadow: bool = true, layer: int = 1
) -> Node3D:
	var root: Node3D = Node3D.new()
	var solid: ArrayMesh = ArrayMesh.new()
	var clear: ArrayMesh = ArrayMesh.new()
	for id: StringName in _surfaces:
		var mesh: ArrayMesh = clear if id in _TRANSPARENT else solid
		_surfaces[id].append_to(mesh, materials.of(id))
	for mesh: ArrayMesh in [solid, clear] as Array[ArrayMesh]:
		if mesh.get_surface_count() == 0:
			continue
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = mesh
		node.layers = layer
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if mesh == clear or not casts_shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
	return root


func to_mesh(materials: BusMaterials) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for id: StringName in _surfaces:
		_surfaces[id].append_to(mesh, materials.of(id))
	return mesh
