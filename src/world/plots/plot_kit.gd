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
## Stücke für die Ferne: glatte Hecken und Reihen aus 1 bis [constant FencePanels.ROW] Pfosten.
const FAR_HEDGE: int = 18
const FAR_POSTS: int = 22
const ITEMS: int = 26
## Ausführungen je Gegenstand.
const _LOOKS: int = 4

var atlas: PartAtlas = PartAtlas.new()
## Zweige der Hecken; sie stehen nur rund um die Kamera und behalten eigene Meshes.
var sprigs: Array[ArrayMesh] = []


func _init(materials: WorldMaterials) -> void:
	var plots: PlotMaterials = materials.plots
	var kinds: int = PlotMaterials.Hedge.size()
	var hedges: Array[HedgeMesher] = []
	for variant: int in HedgeMesher.variants():
		hedges.append(HedgeMesher.new(variant))
		atlas.end_early(atlas.add({ plots.hedge: hedges[variant].build_body() }))
	for variant: int in HedgeMesher.variants():
		var kind: PlotMaterials.Hedge = (variant % kinds) as PlotMaterials.Hedge
		var mesh: ArrayMesh = ArrayMesh.new()
		hedges[variant].build_sprigs(kind).append_to(mesh, plots.hedge_leaves[kind], true)
		sprigs.append(mesh)
		# Hält die Nummern der folgenden Teile an ihrem Platz.
		atlas.register([], mesh.get_aabb())
	for head: int in FencePanels.PICKET_HEADS:
		_add_panel(materials, func(panel: FencePanels) -> void: panel.add_pickets(head))
	for is_ornate: bool in [false, true] as Array[bool]:
		_add_panel(materials, func(panel: FencePanels) -> void: panel.add_bars(is_ornate))
	for is_lying: bool in [false, true] as Array[bool]:
		_add_panel(materials, func(panel: FencePanels) -> void: panel.add_screen(is_lying))
	# Aus der Ferne gehört zu jedem Feld ein Pfosten, bei Drahtzäunen stehen mehrere in Reihe.
	atlas.end_early(_add_panel(materials, func(panel: FencePanels) -> void: panel.add_timber_post()))
	atlas.end_early(_add_panel(materials, func(panel: FencePanels) -> void: panel.add_steel_post()))
	atlas.end_early(_add_panel(materials, func(panel: FencePanels) -> void: panel.add_round_post()))
	for hedge: HedgeMesher in hedges:
		atlas.add_far({ plots.hedge: hedge.build_far_body() })
	for count: int in range(1, FencePanels.ROW + 1):
		var row: FencePanels = FencePanels.new(true)
		row.add_post_row(count)
		atlas.add_far(row.canvas.surfaces(materials))
	for thing: int in Plot.Thing.size():
		for look: int in _LOOKS:
			atlas.add(
				GardenMesher.build(thing as Plot.Thing, look).surfaces(materials), PartAtlas.Role.SOLID,
				GardenMesher.build(thing as Plot.Thing, look, true).surfaces(materials)
			)
	atlas.finish()


## Nummer des Bauteils für einen Gegenstand; [param look] ist eine beliebige Zufallszahl.
static func item(thing: Plot.Thing, look: int) -> int:
	return ITEMS + thing * _LOOKS + look % _LOOKS


static func is_sprig(part: int) -> bool:
	return part >= SPRIGS and part < PICKETS


func _add_panel(materials: WorldMaterials, shape: Callable) -> int:
	var forms: Array[Dictionary] = []
	for is_coarse: bool in [false, true] as Array[bool]:
		var panel: FencePanels = FencePanels.new(is_coarse)
		shape.call(panel)
		forms.append(panel.canvas.surfaces(materials))
	return atlas.add(forms[0], PartAtlas.Role.SOLID, forms[1])
