class_name WorldStreamer
extends Node3D
## Lädt und entlädt Weltkacheln abhängig vom Standort des Betrachters.


class Entry:
	extends RefCounted
	var job: BackgroundJob
	var node: Node3D
	var loaded: bool = false


const TILE_SIZE: float = 256.0
## Verhindert ständiges Laden und Entladen an der Grenze.
const _UNLOAD_MARGIN: float = 120.0
## Neu bewertet wird erst nach dieser Bewegung.
const _UPDATE_DISTANCE: float = 24.0

## Folgt diesem Objekt statt der Kamera, etwa für Kollision rund um den Bus.
var follow: Callable = Callable()

var _layers: Array[TileLayer] = []
var _entries: Array[Dictionary] = []
var _tiles: Rect2i
var _distance_scale: float = 1.0
var _last_focus: Vector3 = Vector3.INF


func _init() -> void:
	name = "WorldStreamer"


func _process(_delta: float) -> void:
	var focus: Vector3 = _last_focus
	if follow.is_valid():
		focus = follow.call()
	else:
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera != null:
			focus = camera.global_position
	if focus.is_finite() and focus.distance_to(_last_focus) > _UPDATE_DISTANCE:
		update_focus(focus)


func _exit_tree() -> void:
	for tiles: Dictionary in _entries:
		for entry: Entry in tiles.values():
			if entry.job != null:
				entry.job.cancel()


func setup(area: Rect2, layers: Array[TileLayer]) -> void:
	var first: Vector2i = tile_of(area.position)
	var last: Vector2i = tile_of(area.end - Vector2.ONE)
	_tiles = Rect2i(first, last - first + Vector2i.ONE)
	_layers = layers
	for _layer: TileLayer in layers:
		_entries.append({})


static func tile_of(place: Vector2) -> Vector2i:
	return Vector2i((place / TILE_SIZE).floor())


static func tile_rect(tile: Vector2i) -> Rect2:
	return Rect2(Vector2(tile) * TILE_SIZE, Vector2(TILE_SIZE, TILE_SIZE))


func set_distance_scale(factor: float) -> void:
	_distance_scale = factor
	refresh()


func _radius_of(layer: TileLayer) -> float:
	return layer.radius * (_distance_scale if layer.scales_with_quality else 1.0)


## Erzwingt die Neubewertung, etwa nach geänderten Ladeentfernungen.
func refresh() -> void:
	if _last_focus.is_finite():
		update_focus(_last_focus)


func update_focus(focus: Vector3) -> void:
	_last_focus = focus
	var center: Vector2 = Vector2(focus.x, focus.z)
	for index: int in _layers.size():
		_unload_distant(index, center)
		_request_near(index, center)
	Jobs.resort()


## Anteil der angeforderten Kacheln, die fertig sind (0–1).
func progress() -> float:
	var total: int = 0
	var loaded: int = 0
	for tiles: Dictionary in _entries:
		for entry: Entry in tiles.values():
			total += 1
			loaded += 1 if entry.loaded else 0
	return loaded / float(total) if total > 0 else 0.0


func is_idle() -> bool:
	return progress() >= 1.0


func loaded_tile_count() -> int:
	var total: int = 0
	for tiles: Dictionary in _entries:
		total += tiles.size()
	return total


static func _distance(tile: Vector2i, center: Vector2) -> float:
	var rect: Rect2 = tile_rect(tile)
	return center.clamp(rect.position, rect.end).distance_to(center)


func _request_near(index: int, center: Vector2) -> void:
	var layer: TileLayer = _layers[index]
	var tiles: Dictionary = _entries[index]
	var radius: float = _radius_of(layer)
	var extent: Vector2 = Vector2(radius, radius)
	var low: Vector2i = tile_of(center - extent).max(_tiles.position)
	var high: Vector2i = tile_of(center + extent).min(_tiles.end - Vector2i.ONE)
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			var tile: Vector2i = Vector2i(x, y)
			var distance: float = _distance(tile, center)
			if distance > radius:
				continue
			if tiles.has(tile):
				var known: Entry = tiles[tile]
				if not known.loaded:
					known.job.priority = distance * layer.priority_factor
				continue
			var entry: Entry = Entry.new()
			tiles[tile] = entry
			entry.job = Jobs.submit(
				layer.build.bind(tile), _on_built.bind(index, tile), distance * layer.priority_factor
			)


func _unload_distant(index: int, center: Vector2) -> void:
	var tiles: Dictionary = _entries[index]
	for tile: Vector2i in tiles.keys():
		if _distance(tile, center) <= _radius_of(_layers[index]) + _UNLOAD_MARGIN:
			continue
		var entry: Entry = tiles[tile]
		entry.job.cancel()
		if entry.node != null:
			entry.node.queue_free()
		tiles.erase(tile)
		_refresh_coarse(index, tile)


func _on_built(data: Variant, index: int, tile: Vector2i) -> void:
	var entry: Entry = _entries[index][tile]
	entry.loaded = true
	if data == null:
		return
	entry.node = _layers[index].instantiate(data)
	if entry.node == null:
		return
	var rect: Rect2 = tile_rect(tile)
	entry.node.position = Vector3(rect.position.x, 0.0, rect.position.y)
	entry.node.visible = not _is_replaced(index, tile)
	add_child(entry.node)
	_refresh_coarse(index, tile)


func _refresh_coarse(index: int, tile: Vector2i) -> void:
	var coarse: int = _layers.find(_layers[index].replaces)
	if coarse < 0:
		return
	var entry: Entry = _entries[coarse].get(tile)
	if entry != null and entry.node != null:
		entry.node.visible = not _is_replaced(coarse, tile)
	_refresh_coarse(coarse, tile)


## Ob bereits eine feinere Ebene an dieser Stelle steht.
func _is_replaced(index: int, tile: Vector2i) -> bool:
	for finer: int in _layers.size():
		if _layers[finer].replaces == _layers[index]:
			var entry: Entry = _entries[finer].get(tile)
			if entry != null and entry.node != null:
				return true
			if _is_replaced(finer, tile):
				return true
	return false
