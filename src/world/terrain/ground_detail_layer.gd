class_name GroundDetailLayer
extends TileLayer
## Hält die feinen Bodenraster rund um den Betrachter als Texturfeld bereit.
##
## Die Ebene einer Kachel ergibt sich aus ihren Koordinaten: Vier Kacheln je Achse wechseln sich ab,
## gleichzeitig geladen sind höchstens drei.

const SLOTS: int = 4
const _RADIUS: float = 90.0

var texture: Texture2DArray = Texture2DArray.new()

var _world: WorldData
var _index: WorldIndex
var _plots: PlotIndex


func _init(world: WorldData, index: WorldIndex, plots: PlotIndex) -> void:
	_world = world
	_index = index
	_plots = plots
	radius = _RADIUS
	scales_with_quality = false
	priority_factor = 0.5
	# Ungeladene Ebenen gelten als befestigt, dort wächst nichts.
	var empty: Image = Image.create_empty(
		GroundDetail.CELLS, GroundDetail.CELLS, false, Image.FORMAT_RG8
	)
	empty.fill(Color(GroundDetail.Cover.PAVED / 255.0, 0.0, 0.0))
	var layers: Array[Image] = []
	for slot: int in SLOTS * SLOTS:
		layers.append(empty)
	texture.create_from_images(layers)


func build(tile: Vector2i) -> Variant:
	return [tile, GroundDetail.create(_world.local(), _index, _plots, tile).to_image()]


func instantiate(data: Variant) -> Node3D:
	var parts: Array = data
	texture.update_layer(parts[1] as Image, slot_of(parts[0] as Vector2i))
	return null


static func slot_of(tile: Vector2i) -> int:
	return posmod(tile.x, SLOTS) + posmod(tile.y, SLOTS) * SLOTS
