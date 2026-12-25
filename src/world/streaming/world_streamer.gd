class_name WorldStreamer
extends Node3D
## Lädt und entlädt Weltkacheln abhängig vom Standort des Betrachters. Jede Ebene teilt die Welt in
## Stücke aus einer oder mehreren Kacheln ([member TileLayer.span]).


class Entry:
	extends RefCounted
	var job: BackgroundJob
	var node: Node3D
	var loaded: bool = false
	## Kacheln des Stücks, die eine feinere Ebene ersetzt, siehe [method TileLayer.cover].
	var covered: int = 0


const TILE_SIZE: float = 256.0
## Verhindert ständiges Laden und Entladen an der Grenze.
const _UNLOAD_MARGIN: float = 120.0
## Neu bewertet wird eine Ebene erst nach dieser Bewegung, weit reichende Ebenen erst nach einem
## Anteil ihrer Ladeentfernung.
const _UPDATE_DISTANCE: float = 24.0
const _UPDATE_SHARE: float = 0.04

## Folgt diesem Objekt statt der Kamera, etwa für Kollision rund um den Bus.
var follow: Callable = Callable()

var _layers: Array[TileLayer] = []
var _entries: Array[Dictionary] = []
var _tiles: Rect2i
## Stücke ganz in diesem Rechteck bleiben leer.
var _hole: Rect2
var _distance_scale: float = 1.0
var _last_focus: Vector3 = Vector3.INF
## Standort je Ebene bei ihrer letzten Bewertung.
var _centers: PackedVector2Array = []
var _turn: int = 0
## Angeforderte und davon noch nicht fertige Stücke.
var _requested: int = 0
var _open: int = 0


func _init() -> void:
	name = "WorldStreamer"
	# Kacheln stehen still. Mit Interpolation läse Godot jedes neue MultiMesh von der Grafikkarte
	# zurück und wartete dafür auf das laufende Bild.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(_delta: float) -> void:
	var focus: Vector3 = _last_focus
	if follow.is_valid():
		focus = follow.call()
	else:
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera != null:
			focus = camera.global_position
	if focus.is_finite() and not _layers.is_empty():
		_last_focus = focus
		_advance(Vector2(focus.x, focus.z))


## Bewertet höchstens eine Ebene je Bild neu; alle auf einmal gäben einen Ruckler.
func _advance(center: Vector2) -> void:
	for _step: int in _layers.size():
		_turn = (_turn + 1) % _layers.size()
		var limit: float = maxf(_UPDATE_DISTANCE, _radius_of(_layers[_turn]) * _UPDATE_SHARE)
		if center.distance_to(_centers[_turn]) > limit:
			_update_layer(_turn, center)
			Jobs.resort()
			return


func _exit_tree() -> void:
	for tiles: Dictionary in _entries:
		for entry: Entry in tiles.values():
			if entry.job != null:
				entry.job.cancel()


func setup(area: Rect2, layers: Array[TileLayer], hole: Rect2 = Rect2()) -> void:
	_hole = hole
	var first: Vector2i = tile_of(area.position)
	var last: Vector2i = tile_of(area.end - Vector2.ONE)
	_tiles = Rect2i(first, last - first + Vector2i.ONE)
	_layers = layers
	for _layer: TileLayer in layers:
		_entries.append({})
		_centers.append(Vector2.INF)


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


## Bewertet alle Ebenen sofort, etwa beim Start oder nach einem Ortswechsel.
func update_focus(focus: Vector3) -> void:
	_last_focus = focus
	for index: int in _layers.size():
		_update_layer(index, Vector2(focus.x, focus.z))
	Jobs.resort()


func _update_layer(index: int, center: Vector2) -> void:
	_centers[index] = center
	_unload_distant(index, center)
	_request_near(index, center)


func is_idle() -> bool:
	return _requested > 0 and _open == 0


func open_count() -> int:
	return _open


## Anteil der angeforderten Stücke im Umkreis von [param reach] Metern, die fertig sind (0–1).
func progress(reach: float = INF) -> float:
	if is_inf(reach):
		return 1.0 - _open / float(_requested) if _requested > 0 else 0.0
	var total: int = 0
	var loaded: int = 0
	for index: int in _entries.size():
		var pieces: Dictionary = _entries[index]
		for piece: Vector2i in pieces:
			if _distance(_layers[index], piece, _centers[index]) <= reach:
				total += 1
				loaded += 1 if (pieces[piece] as Entry).loaded else 0
	return loaded / float(total) if total > 0 else 0.0


func loaded_tile_count() -> int:
	return _requested


## Ob rund um eine Stelle im Umkreis von [param reach] Metern alles fertig dasteht.
func is_complete(center: Vector2, reach: float) -> bool:
	for index: int in _layers.size():
		var layer: TileLayer = _layers[index]
		for piece: Vector2i in _pieces_around(layer, center, reach):
			var entry: Entry = _entries[index].get(piece)
			if entry == null or not entry.loaded:
				return false
			if entry.node != null and not layer.is_settled(entry.node):
				return false
	return true


## Stücke einer Ebene im Umkreis, ohne das Loch in der Mitte.
func _pieces_around(layer: TileLayer, center: Vector2, reach: float) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var extent: Vector2 = Vector2(reach, reach)
	var low: Vector2i = layer.piece_of(tile_of(center - extent).max(_tiles.position))
	var high: Vector2i = layer.piece_of(tile_of(center + extent).min(_tiles.end - Vector2i.ONE))
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			var piece: Vector2i = Vector2i(x, y)
			if _distance(layer, piece, center) <= reach and not _hole.encloses(layer.rect_of(piece)):
				result.append(piece)
	return result


static func _distance(layer: TileLayer, piece: Vector2i, center: Vector2) -> float:
	var rect: Rect2 = layer.rect_of(piece)
	return center.clamp(rect.position, rect.end).distance_to(center)


func _request_near(index: int, center: Vector2) -> void:
	var layer: TileLayer = _layers[index]
	var pieces: Dictionary = _entries[index]
	for piece: Vector2i in _pieces_around(layer, center, _radius_of(layer)):
		var priority: float = _distance(layer, piece, center) * layer.priority_factor
		if pieces.has(piece):
			var known: Entry = pieces[piece]
			if not known.loaded:
				known.job.priority = priority
			continue
		var entry: Entry = Entry.new()
		pieces[piece] = entry
		_requested += 1
		_open += 1
		entry.job = Jobs.submit(layer.build.bind(piece), _on_built.bind(index, piece), priority)


func _unload_distant(index: int, center: Vector2) -> void:
	var layer: TileLayer = _layers[index]
	var pieces: Dictionary = _entries[index]
	for piece: Vector2i in pieces.keys():
		if _distance(layer, piece, center) <= _radius_of(layer) + _UNLOAD_MARGIN:
			continue
		var entry: Entry = pieces[piece]
		entry.job.cancel()
		if entry.node != null:
			entry.node.queue_free()
		pieces.erase(piece)
		_requested -= 1
		_open -= 0 if entry.loaded else 1
		_refresh_coarse(index, layer.tiles_of(piece))


func _on_built(data: Variant, index: int, piece: Vector2i) -> void:
	var layer: TileLayer = _layers[index]
	var entry: Entry = _entries[index][piece]
	entry.loaded = true
	_open -= 1
	if data == null:
		return
	entry.node = layer.instantiate(data)
	if entry.node == null:
		return
	var rect: Rect2 = layer.rect_of(piece)
	entry.node.position = Vector3(rect.position.x, 0.0, rect.position.y)
	var tiles: Array[Vector2i] = layer.tiles_of(piece)
	for number: int in tiles.size():
		entry.covered |= int(_is_replaced(index, tiles[number])) << number
	layer.cover(entry.node, entry.covered)
	add_child(entry.node)
	_refresh_coarse(index, tiles)


## Blendet die gröberen Ebenen an der Stelle dieser Kacheln aus oder wieder ein.
func _refresh_coarse(index: int, tiles: Array[Vector2i]) -> void:
	var coarse: int = _layers.find(_layers[index].replaces)
	if coarse < 0:
		return
	var layer: TileLayer = _layers[coarse]
	for tile: Vector2i in tiles:
		var entry: Entry = _entries[coarse].get(layer.piece_of(tile))
		if entry == null or entry.node == null:
			continue
		var bit: int = 1 << layer.place_of(tile)
		entry.covered = entry.covered | bit if _is_replaced(coarse, tile) else entry.covered & ~bit
		layer.cover(entry.node, entry.covered)
	_refresh_coarse(coarse, tiles)


## Ob bereits eine feinere Ebene an dieser Stelle steht.
func _is_replaced(index: int, tile: Vector2i) -> bool:
	for finer: int in _layers.size():
		if _layers[finer].replaces == _layers[index]:
			var entry: Entry = _entries[finer].get(_layers[finer].piece_of(tile))
			if entry != null and entry.node != null:
				return true
			if _is_replaced(finer, tile):
				return true
	return false
