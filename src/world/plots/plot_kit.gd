class_name PlotKit
extends RefCounted
## Vorgefertigte Bauteile der Grundstücke. Kacheln speichern nur, wo welches Teil steht.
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

var atlas: PartAtlas = PartAtlas.new()
## Zweige der Hecken; sie stehen nur rund um die Kamera und behalten eigene Meshes.
var sprigs: Array[ArrayMesh] = []

var _materials: WorldMaterials


func _init(materials: WorldMaterials) -> void:
	_materials = materials
	var plots: PlotMaterials = materials.plots
	var kinds: int = PlotMaterials.Hedge.size()
	var hedges: Array[HedgeMesher] = []
	for variant: int in HedgeMesher.variants():
		hedges.append(HedgeMesher.new(variant))
		atlas.add({ plots.hedge: hedges[variant].build_body() })
	for variant: int in HedgeMesher.variants():
		var kind: PlotMaterials.Hedge = (variant % kinds) as PlotMaterials.Hedge
		var mesh: ArrayMesh = ArrayMesh.new()
		hedges[variant].build_sprigs(kind).append_to(mesh, plots.hedge_leaves[kind], true)
		sprigs.append(mesh)
		# Hält die Nummern der folgenden Teile an ihrem Platz.
		atlas.register([], mesh.get_aabb())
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
			atlas.add(GardenMesher.build(thing as Plot.Thing, look).surfaces(_materials))
	atlas.finish()


## Nummer des Bauteils für einen Gegenstand; [param look] ist eine beliebige Zufallszahl.
static func item(thing: Plot.Thing, look: int) -> int:
	return ITEMS + thing * _LOOKS + look % _LOOKS


static func is_sprig(part: int) -> bool:
	return part >= SPRIGS and part < PICKETS


func _add_panel(shape: Callable) -> void:
	var panel: FencePanels = FencePanels.new()
	shape.call(panel)
	atlas.add(panel.canvas.surfaces(_materials))
