class_name PlotKit
extends RefCounted
## Vorgefertigte Bauteile der Grundstücke. Kacheln speichern nur, wo welches Teil steht; jedes
## Mesh gibt es einmal, mit eigenen Detailstufen.
##
## Teile sind durchnummeriert: Anfang der Gruppe plus Ausführung.

const HEDGE: int = 0
const SPRIGS: int = 4
const PICKETS: int = 8
const BARS: int = 11
const SCREEN: int = 13
const TIMBER_POST: int = 15
const STEEL_POST: int = 16
const ROUND_POST: int = 17
const ITEMS: int = 18
## Ausführungen je Gegenstand.
const _LOOKS: int = 4

var meshes: Array[ArrayMesh] = []

var _materials: WorldMaterials


func _init(materials: WorldMaterials) -> void:
	_materials = materials
	var plots: PlotMaterials = materials.plots
	var kinds: int = PlotMaterials.Hedge.size()
	var hedges: Array[HedgeMesher] = []
	for variant: int in HedgeMesher.variants():
		hedges.append(HedgeMesher.new(variant))
		_add_surface(hedges[variant].build_body(), plots.hedge)
	for variant: int in HedgeMesher.variants():
		var kind: PlotMaterials.Hedge = (variant % kinds) as PlotMaterials.Hedge
		_add_surface(hedges[variant].build_sprigs(kind), plots.hedge_leaves[kind])
	for head: int in FencePanels.PICKET_HEADS:
		_add_panel(func(panel: FencePanels) -> void: panel.add_pickets(head))
	for is_ornate: bool in [false, true] as Array[bool]:
		_add_panel(func(panel: FencePanels) -> void: panel.add_bars(is_ornate))
	for is_lying: bool in [false, true] as Array[bool]:
		_add_panel(func(panel: FencePanels) -> void: panel.add_screen(is_lying))
	_add_panel(func(panel: FencePanels) -> void: panel.add_timber_post())
	_add_panel(func(panel: FencePanels) -> void: panel.add_steel_post())
	_add_panel(func(panel: FencePanels) -> void: panel.add_round_post())
	for thing: int in Plot.Thing.size():
		for look: int in _LOOKS:
			_add_canvas(GardenMesher.build(thing as Plot.Thing, look))


## Nummer des Bauteils für einen Gegenstand; [param look] ist eine beliebige Zufallszahl.
static func item(thing: Plot.Thing, look: int) -> int:
	return ITEMS + thing * _LOOKS + look % _LOOKS


static func is_sprig(part: int) -> bool:
	return part >= SPRIGS and part < PICKETS


func _add_surface(surface: SurfaceBuilder, material: Material) -> void:
	var mesh: ArrayMesh = ArrayMesh.new()
	surface.append_to(mesh, material, true)
	meshes.append(mesh)


func _add_panel(shape: Callable) -> void:
	var panel: FencePanels = FencePanels.new()
	shape.call(panel)
	_add_canvas(panel.canvas)


func _add_canvas(canvas: PlotCanvas) -> void:
	meshes.append(MeshLodBuilder.with_lods(canvas.to_mesh(_materials)))
