class_name PlotCanvas
extends PartCanvas
## Leinwand für Grundstücke: zusätzlich Bodenbeläge und Drahtgeflecht. Die vorgefertigten Teile
## stammen aus [PlotKit].

## Reihenfolge wie [enum Plot.Paving].
var paving: Array[SurfaceBuilder] = []
var wire: SurfaceBuilder


func _init(p_origin: Vector3, p_is_coarse: bool = false) -> void:
	super(p_origin, p_is_coarse)
	wire = create_builder(true)
	for _paving: int in Plot.Paving.size():
		paving.append(create_builder(false))


func surfaces(materials: WorldMaterials) -> Dictionary[ShaderMaterial, SurfaceBuilder]:
	var result: Dictionary[ShaderMaterial, SurfaceBuilder] = super(materials)
	result[materials.plots.wire] = wire
	return result


func to_mesh(materials: WorldMaterials) -> TileMesh:
	var mesh: TileMesh = super(materials)
	for kind: int in Plot.Paving.size():
		mesh.add_flat(paving[kind], materials.plots.paving[kind], true)
	return mesh
