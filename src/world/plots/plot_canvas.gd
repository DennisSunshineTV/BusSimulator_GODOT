class_name PlotCanvas
extends PartCanvas
## Leinwand für Grundstücke: zusätzlich Bodenbeläge und Drahtgeflecht. Die vorgefertigten Teile
## stammen aus [PlotKit].

## Reihenfolge wie [enum Plot.Paving].
var paving: Array[SurfaceBuilder] = []
var wire: SurfaceBuilder = SurfaceBuilder.new()


func _init(p_origin: Vector3) -> void:
	super(p_origin)
	for _paving: int in Plot.Paving.size():
		paving.append(SurfaceBuilder.new())


func surfaces(materials: WorldMaterials) -> Dictionary[ShaderMaterial, SurfaceBuilder]:
	var result: Dictionary[ShaderMaterial, SurfaceBuilder] = super(materials)
	result[materials.plots.wire] = wire
	return result


func to_mesh(materials: WorldMaterials) -> ArrayMesh:
	var mesh: ArrayMesh = super(materials)
	for kind: int in Plot.Paving.size():
		paving[kind].append_to(mesh, materials.plots.paving[kind], true)
	return mesh
