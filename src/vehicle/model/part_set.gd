class_name PartSet
extends RefCounted
## Baugruppe eines Busses: je Material eine Oberfläche. Entsteht im Hintergrund.

const PAINT: StringName = &"paint"
const GLASS: StringName = &"glass"
## Klare Seitenscheibe des Fahrers und die Frontscheibe mit Wischern.
const WINDSCREEN: StringName = &"windscreen"
const WIPED_GLASS: StringName = &"wiped_glass"
const TRIM: StringName = &"trim"
## Hochglanzschwarz und verchromte Teile.
const GLOSS: StringName = &"gloss"
const CHROME: StringName = &"chrome"
## Klarglas über Leuchten und Instrumenten.
const LENS: StringName = &"lens"
## Zeichen aus dem [SymbolSheet]: aufgeklebt oder hinterleuchtet.
const SYMBOL: StringName = &"symbol"
const SYMBOL_LIT: StringName = &"symbol_lit"
## Kontrollleuchten des Fahrerplatzes, siehe [BusMaterials.Pilot].
const PILOT: StringName = &"pilot"
const STEEL: StringName = &"steel"
const RUBBER: StringName = &"rubber"
const PLASTIC: StringName = &"plastic"
## Genarbter, weicher Kunststoff: Lenkrad, Armlehnen.
const SOFT: StringName = &"soft"
const FLOOR: StringName = &"floor"
const FABRIC: StringName = &"fabric"
const RAIL: StringName = &"rail"
const REFLECTOR: StringName = &"reflector"
const HEADLIGHT: StringName = &"headlight"
const HIGH_BEAM: StringName = &"high_beam"
const FOG_LIGHT: StringName = &"fog_light"
const DAYLIGHT: StringName = &"daylight"
const TAIL: StringName = &"tail"
const BRAKE: StringName = &"brake"
const REVERSE: StringName = &"reverse"
const INDICATOR_LEFT: StringName = &"indicator_left"
const INDICATOR_RIGHT: StringName = &"indicator_right"
const CEILING_LIGHT: StringName = &"ceiling_light"
const DISPLAY: StringName = &"display"
const CLUSTER: StringName = &"cluster"
## Bildschirme für die Fahrgäste, siehe [PassengerScreen].
const SCREEN: StringName = &"screen"
const BUTTON: StringName = &"button"

const _TRANSPARENT: Array[StringName] = [
	GLASS, WINDSCREEN, WIPED_GLASS, LENS, SYMBOL, SYMBOL_LIT
]

var _surfaces: Dictionary[StringName, SurfaceBuilder] = {}


func on(material: StringName) -> SurfaceBuilder:
	if not _surfaces.has(material):
		_surfaces[material] = SurfaceBuilder.new()
	return _surfaces[material]


func surface_ids() -> Array[StringName]:
	return _surfaces.keys()


func is_empty() -> bool:
	return _surfaces.is_empty()


## Verschiebt alle Punkte, etwa auf einen Drehpunkt.
func move(by: Vector3) -> void:
	var shift: Transform3D = Transform3D(Basis.IDENTITY, by)
	for surface: SurfaceBuilder in _surfaces.values():
		surface.vertices = shift * surface.vertices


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


## Lässt die Deckenbeleuchtung an den Meshes eines Teils erst zwischen den Stellen [param from] (z im
## Wagenteil) von vorn nach hinten zunehmen.
static func fade_cabin_light(part: Node3D, from: Vector2) -> void:
	for node: Node in part.get_children():
		(node as MeshInstance3D).set_instance_shader_parameter(
			&"cabin_start", from - Vector2.ONE * part.position.z
		)


func to_mesh(materials: BusMaterials) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for id: StringName in _surfaces:
		_surfaces[id].append_to(mesh, materials.of(id))
	return mesh
