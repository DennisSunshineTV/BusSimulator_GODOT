class_name LoadingScreen
extends CanvasLayer
## Ladebildschirm mit Fortschrittsbalken und sanfter Ausblendung.

signal closed

const _FADE_SECONDS: float = 0.45
const _BAR_HEIGHT: float = 4.0
## Ab hier zeigt der Bildschirm rechts die Karte; links läuft sie in den Hintergrund aus.
const _MAP_LEFT: float = 0.4
const _MAP_MARGIN: float = 130.0

var _root: ColorRect = ColorRect.new()
var _heading: Label
var _subject: HBoxContainer = HBoxContainer.new()
var _badge: LineBadge = LineBadge.create("", 32.0)
var _target: Label
var _status: Label
var _bar: ProgressBar = ProgressBar.new()
var _map: MapView = MapView.new()
var _tween: Tween


func _init() -> void:
	layer = 100
	# Er blendet auch dann aus, wenn das Spiel dahinter schon in der Pause wartet.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_root.color = UiStyle.BACKGROUND
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_add_map()
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 120)
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(column)
	_heading = UiStyle.label("", 60, UiStyle.TEXT, UiStyle.Weight.LIGHT)
	column.add_child(_heading)
	_subject.add_theme_constant_override("separation", 14)
	column.add_child(_subject)
	_subject.add_child(_badge)
	_target = UiStyle.label("", 22, UiStyle.TEXT_MUTED)
	_subject.add_child(_target)
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = 40.0
	column.add_child(gap)
	_status = UiStyle.label("", 18, UiStyle.TEXT_MUTED)
	column.add_child(_status)
	_add_bar()
	_add_attribution()
	visible = false


func _add_map() -> void:
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.anchor_left = _MAP_LEFT
	_map.corner = 0.0
	_map.shows_names = true
	_map.resized.connect(_fit_map)
	_root.add_child(_map)
	var gradient: Gradient = Gradient.new()
	gradient.colors = [UiStyle.BACKGROUND, Color(UiStyle.BACKGROUND, 0.0)]
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	var veil: TextureRect = TextureRect.new()
	veil.texture = texture
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.anchor_left = _MAP_LEFT - 0.01
	veil.anchor_right = _MAP_LEFT + 0.3
	_root.add_child(veil)


func _fit_map() -> void:
	if _map.is_node_ready() and _map.route != null:
		_map.fit(MapView.area_of(_map.route), _MAP_MARGIN)


## Dünner Balken über die ganze Breite am unteren Rand.
func _add_bar() -> void:
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", UiStyle.flat(Color(1.0, 1.0, 1.0, 0.08)))
	_bar.add_theme_stylebox_override("fill", UiStyle.flat(UiStyle.ACCENT))
	_bar.custom_minimum_size.y = _BAR_HEIGHT
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_bar)


## Herkunft der Geodaten; ihre Nennung verlangen die Lizenzen.
func _add_attribution() -> void:
	var note: Label = UiStyle.label(WorldData.ATTRIBUTION, 13, UiStyle.TEXT_MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 36)
	note.offset_left = 120.0
	note.offset_right = -120.0
	note.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(note)


func open() -> void:
	if _tween != null:
		_tween.kill()
	_root.modulate.a = 1.0
	_status.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	_show_subject()
	visible = true
	show_progress(0.0, "Wird geladen")


## Vor einer Linienfahrt stehen hier schon Linie und Ziel.
func _show_subject() -> void:
	var is_trip: bool = GameSession.is_driving and GameSession.mode == GameSession.Mode.LINE
	_badge.visible = is_trip
	if is_trip:
		var trip: Trip = GameSession.trip()
		_badge.line = trip.route.line
		_heading.text = trip.route.destination
		_target.text = "ab %s um %s Uhr" % [trip.route.stops[0].full_name(), trip.planned_text(0)]
	else:
		_heading.text = "Bus-Simulator"
		_target.text = "Ochtendung – Bassenheim – Mülheim-Kärlich"
	_map.show_route(GameSession.route(), UiStyle.line_color(GameSession.route().line))
	_fit_map()


func show_progress(fraction: float, text: String) -> void:
	_bar.value = fraction
	_status.text = text


func show_error(text: String) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", UiStyle.BAD)


func close() -> void:
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", 0.0, _FADE_SECONDS)
	_tween.tween_callback(_on_faded_out)


func _on_faded_out() -> void:
	hide()
	closed.emit()
