class_name StartPage
extends MenuPage
## Haltestelle, an der die freie Fahrt beginnt: Liste nach Orten und Karte.

const _LIST_WIDTH: float = 420.0
const _ZOOM: float = 0.42

var _rows: Dictionary[GameSession.StartPoint, RowButton] = {}
var _map: MapView = MapView.new()


func _init() -> void:
	super("Start", 940.0)
	var halves: HBoxContainer = HBoxContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_theme_constant_override("separation", 24)
	add_child(halves)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size.x = _LIST_WIDTH
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	halves.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	_fill(list)
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.shows_names = true
	_map.has_bus = true
	var stops: Array[LineStop] = []
	for point: GameSession.StartPoint in GameSession.start_points():
		stops.append(point.stop)
	_map.show_stops(stops)
	_map.resized.connect(_center_map)
	halves.add_child(_map)


func _fill(list: VBoxContainer) -> void:
	var group: ButtonGroup = ButtonGroup.new()
	var points: Array[GameSession.StartPoint] = GameSession.start_points().duplicate()
	points.sort_custom(func(a: GameSession.StartPoint, b: GameSession.StartPoint) -> bool:
		return a.title().naturalnocasecmp_to(b.title()) < 0
	)
	var village: String = ""
	for point: GameSession.StartPoint in points:
		if point.stop.village != village:
			village = point.stop.village
			var caption: Label = UiStyle.label(village, 16, UiStyle.TEXT_MUTED)
			caption.custom_minimum_size.y = 34.0
			caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			list.add_child(caption)
		var row: RowButton = RowButton.create(point.stop.name, "→  " + point.route.destination, group)
		row.pressed.connect(_choose.bind(point))
		list.add_child(row)
		_rows[point] = row


func _choose(point: GameSession.StartPoint) -> void:
	GameSession.start = point
	refresh()
	changed.emit()


func refresh() -> void:
	var point: GameSession.StartPoint = GameSession.current_start()
	_rows[point].button_pressed = true
	_map.next_stop = _map.stops.find(point.stop)
	_center_map()


func _center_map() -> void:
	if not _map.is_node_ready():
		return
	var point: GameSession.StartPoint = GameSession.current_start()
	_map.focus = Vector2(point.stop.kerb.x, point.stop.kerb.z)
	_map.bus_place = _map.focus
	_map.bus_heading = point.route.heading_at(point.stop.distance)
	_map.zoom = _ZOOM
	_map.refresh()


func first_focus() -> Control:
	return _rows[GameSession.current_start()]
