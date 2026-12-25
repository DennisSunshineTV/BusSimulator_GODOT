class_name PlotIndex
extends RefCounted
## Fertig gestaltete Grundstücke je Kachel, aus allen Threads abrufbar.

## Reicht für alle Kacheln, die gleichzeitig Baumbilder zeigen.
const _CACHED_TILES: int = 400

var _world: WorldData
## Nur schwach, weil das Verzeichnis seinerseits diese Grundstücke hält.
var _index: WeakRef
var _plots: TileCache = TileCache.new(_plan, _CACHED_TILES)


func _init(world: WorldData, index: WorldIndex) -> void:
	_world = world
	_index = weakref(index)


func _plan(tile: Vector2i) -> Array[Plot]:
	var world: WorldData = _world.local()
	var index: WorldIndex = _index.get_ref()
	var plots: Array[Plot] = PlotPlanner.new(world, index).plan(tile)
	var designer: PlotDesigner = PlotDesigner.new(world, index)
	for plot: Plot in plots:
		designer.design(plot)
	return plots


## Grundstücke, deren Haus zu dieser Kachel gehört. Sie dürfen über den Rand ragen.
func of(tile: Vector2i) -> Array[Plot]:
	return _plots.fetch(tile)


## Alle Grundstücke, die in die Kachel hineinragen können.
func around(tile: Vector2i) -> Array[Plot]:
	var area: Rect2 = WorldStreamer.tile_rect(tile)
	var result: Array[Plot] = []
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for plot: Plot in of(tile + Vector2i(x, y)):
				if plot.bounds.intersects(area):
					result.append(plot)
	return result
