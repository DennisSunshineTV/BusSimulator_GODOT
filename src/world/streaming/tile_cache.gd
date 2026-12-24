class_name TileCache
extends RefCounted
## Zwischenspeicher für Kacheldaten, die mehrere Ebenen aus verschiedenen Threads abfragen.
## Jede Kachel wird nur einmal berechnet; wer zu früh fragt, wartet auf das Ergebnis.


class Entry:
	extends RefCounted
	var mutex: Mutex = Mutex.new()
	var is_ready: bool = false
	var value: Variant
	var last_use: int = 0


var _create: Callable
var _limit: int
var _mutex: Mutex = Mutex.new()
var _entries: Dictionary[Vector2i, Entry] = {}
var _uses: int = 0


## [param create] erhält die Kachel und liefert ihre Daten. Gibt es mehr als [param limit]
## Kacheln, wird die am längsten ungenutzte vergessen.
func _init(create: Callable, limit: int) -> void:
	_create = create
	_limit = limit


func fetch(tile: Vector2i) -> Variant:
	_mutex.lock()
	_uses += 1
	if not _entries.has(tile):
		if _entries.size() >= _limit:
			_forget_oldest()
		_entries[tile] = Entry.new()
	var entry: Entry = _entries[tile]
	entry.last_use = _uses
	_mutex.unlock()
	entry.mutex.lock()
	if not entry.is_ready:
		entry.value = _create.call(tile)
		entry.is_ready = true
	entry.mutex.unlock()
	return entry.value


func size() -> int:
	return _entries.size()


func _forget_oldest() -> void:
	var oldest: Vector2i = Vector2i.ZERO
	var best: int = _uses
	for tile: Vector2i in _entries:
		if _entries[tile].is_ready and _entries[tile].last_use < best:
			best = _entries[tile].last_use
			oldest = tile
	if best < _uses:
		_entries.erase(oldest)
