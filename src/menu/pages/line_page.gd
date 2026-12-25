class_name LinePage
extends MenuPage
## Linie und Fahrtrichtung mit Linienweg und Haltestellen.

const _MAP_MARGIN: float = 56.0

var _tiles: Array[TileButton] = []
var _directions: Segments = Segments.create([])
var _summary: Label
var _stops: StopList = StopList.new()
var _map: MapView = MapView.new()
var _shown: LineRoute


func _init() -> void:
	super("Linie", 940.0)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	var group: ButtonGroup = ButtonGroup.new()
	for line: String in LineNetwork.shared().lines():
		var tile: TileButton = TileButton.create(Vector2(0.0, 60.0), group)
		tile.line = line
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.pressed.connect(_choose_line.bind(line))
		row.add_child(tile)
		_tiles.append(tile)
	_directions.chosen.connect(_choose_direction)
	add_child(_directions)
	_summary = UiStyle.label("", 17, UiStyle.TEXT_MUTED)
	add_child(_summary)
	_add_body()


func _add_body() -> void:
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.shows_names = true
	_map.resized.connect(_fit_map)
	add_child(_map)
	add_child(_stops)


func _choose_line(line: String) -> void:
	if line == GameSession.line:
		return
	GameSession.line = line
	GameSession.departure = -1
	refresh()
	changed.emit()


func _choose_direction(direction: int) -> void:
	GameSession.direction = direction
	GameSession.departure = -1
	refresh()
	changed.emit()


func refresh() -> void:
	var routes: Array[LineRoute] = LineNetwork.shared().directions(GameSession.line)
	var route: LineRoute = GameSession.route()
	for tile: TileButton in _tiles:
		tile.set_pressed_no_signal(tile.line == GameSession.line)
	if route != _shown:
		if _shown == null or _shown.line != route.line:
			var targets: PackedStringArray = []
			for candidate: LineRoute in routes:
				targets.append("→  " + candidate.destination)
			_directions.show_texts(targets, GameSession.direction)
		_shown = route
		_map.show_route(route, UiStyle.line_color(route.line))
		_fit_map()
	_summary.text = "%d Halte   ·   %s km   ·   %d Minuten" % [
		route.stops.size(), ("%.1f" % ((route.stops[-1].distance - route.stops[0].distance) / 1000.0)).replace(".", ","),
		route.duration(),
	]
	_stops.color = UiStyle.line_color(route.line)
	_stops.show_rows(StopList.rows_of(GameSession.trip()))


func _fit_map() -> void:
	if _shown != null and _map.is_node_ready():
		_map.fit(MapView.area_of(_shown), _MAP_MARGIN)


func first_focus() -> Control:
	for tile: TileButton in _tiles:
		if tile.button_pressed:
			return tile
	return _tiles[0]
