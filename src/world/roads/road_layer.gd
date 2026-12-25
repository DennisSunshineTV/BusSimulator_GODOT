class_name RoadLayer
extends TileLayer
## Fahrbahnen, Kreuzungen und Brücken. Den Straßenrand zeichnet [RoadsideLayer] in der Nähe.
## Ein Stück umfasst vier Kacheln, damit jeder Belag dort nur einen Zeichenaufruf kostet.

var _index: WorldIndex
var _materials: WorldMaterials


func _init(index: WorldIndex, materials: WorldMaterials, p_radius: float) -> void:
	_index = index
	_materials = materials
	radius = p_radius
	priority_factor = 0.8
	span = 2


func build(piece: Vector2i) -> Variant:
	var start: Vector2 = rect_of(piece).position
	var flat: Dictionary[ShaderMaterial, SurfaceBuilder] = {}
	var raised: Dictionary[ShaderMaterial, SurfaceBuilder] = {}
	for tile: Vector2i in tiles_of(piece):
		var surfaces: RoadSurfaces = _index.road_surfaces(tile)
		var offset: Vector3 = surfaces.origin - Vector3(start.x, 0.0, start.y)
		var concrete: SurfaceBuilder = surfaces.parts[RoadSurfaces.Part.CONCRETE]
		_join(raised, _materials.concrete, concrete, offset)
		_join(raised, _materials.metal, surfaces.parts[RoadSurfaces.Part.METAL], offset)
		# Auf einer Brücke ist die Fahrbahn das Dach über dem Weg darunter.
		var target: Dictionary[ShaderMaterial, SurfaceBuilder] = flat if concrete.is_empty() else raised
		for roads: Dictionary[WorldTypes.Surface, SurfaceBuilder] in [surfaces.roads, surfaces.through]:
			for surface: WorldTypes.Surface in roads:
				_join(target, _materials.road(surface), roads[surface], offset)
	var mesh: TileMesh = TileMesh.new()
	for material: ShaderMaterial in flat:
		mesh.add_flat(flat[material], material)
	for material: ShaderMaterial in raised:
		mesh.add_raised(raised[material], material, material == _materials.concrete)
	return mesh if not mesh.is_empty() else null


static func _join(
	target: Dictionary[ShaderMaterial, SurfaceBuilder], material: ShaderMaterial,
	surface: SurfaceBuilder, offset: Vector3
) -> void:
	if surface.is_empty():
		return
	if not target.has(material):
		target[material] = SurfaceBuilder.new()
	target[material].append_moved(surface, offset)


func instantiate(data: Variant) -> Node3D:
	return (data as TileMesh).instantiate(GeometryInstance3D.GI_MODE_STATIC)
