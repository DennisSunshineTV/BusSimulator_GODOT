class_name CarLayer
extends TileLayer
## Geparkte Autos einer Kachel. Jedes ist ein eigenes Objekt mit eigener Detailstufe; gleiche
## Modelle fasst der Renderer selbst zu einem Zeichenaufruf zusammen.

var _placer: CarPlacer
var _library: CarLibrary


func _init(placer: CarPlacer, p_radius: float) -> void:
	_placer = placer
	_library = CarLibrary.shared()
	radius = p_radius
	priority_factor = 1.15


func build(tile: Vector2i) -> Variant:
	var spots: Array[CarSpot] = _placer.place(tile)
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	for spot: CarSpot in spots:
		spot.place.origin -= Vector3(corner.x, 0.0, corner.y)
	if spots.is_empty():
		return null
	return spots


func instantiate(data: Variant) -> Node3D:
	var root: Node3D = Node3D.new()
	for spot: CarSpot in data as Array[CarSpot]:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = _library.meshes[spot.model]
		node.set_instance_shader_parameter(&"paint", spot.paint)
		node.transform = spot.place
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(node)
	return root
