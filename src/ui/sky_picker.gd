class_name SkyPicker
extends VBoxContainer
## Auswahl von Wetter und Jahreszeit, bei freier Fahrt auch von Uhrzeit und Zeitablauf.

const _COLUMNS: int = 4
const _TILE: Vector2 = Vector2(104.0, 92.0)
const _SPEEDS: PackedStringArray = ["steht", "1×", "5×", "15×", "60×"]

var tiles: Array[TileButton] = []

var _seasons: Segments
var _clock_box: VBoxContainer = VBoxContainer.new()
var _clock: HSlider = HSlider.new()
var _clock_text: Label
var _speeds: Segments


func _init() -> void:
	add_theme_constant_override("separation", 22)
	_add_weather()
	_seasons = Segments.create(Season.NAMES)
	_seasons.chosen.connect(func(index: int) -> void: Settings.change(SettingKeys.SEASON, index))
	_add_block("Jahreszeit", _seasons)
	_add_clock()
	Settings.changed.connect(func(_key: StringName, _value: Variant) -> void: refresh())


func _add_block(caption: String, content: Control) -> void:
	var block: VBoxContainer = VBoxContainer.new()
	block.add_theme_constant_override("separation", 8)
	if not caption.is_empty():
		block.add_child(UiStyle.label(caption, 16, UiStyle.TEXT_MUTED))
	block.add_child(content)
	add_child(block)


func _add_weather() -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = _COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	var group: ButtonGroup = ButtonGroup.new()
	var names: PackedStringArray = Settings.definition_of(SettingKeys.WEATHER).choices
	for index: int in names.size():
		var tile: TileButton = TileButton.create(_TILE, group)
		tile.caption = names[index]
		tile.glyph = Glyph.Kind.CHANGING + index
		tile.pressed.connect(func() -> void: Settings.change(SettingKeys.WEATHER, index))
		grid.add_child(tile)
		tiles.append(tile)
	_add_block("", grid)


## Der Regler zeigt die laufende Spielzeit, nicht die gespeicherte Startzeit.
func _add_clock() -> void:
	var definition: SettingDefinition = Settings.definition_of(SettingKeys.START_HOUR)
	_clock_box.add_theme_constant_override("separation", 10)
	add_child(_clock_box)
	var line: HBoxContainer = HBoxContainer.new()
	_clock_box.add_child(line)
	var caption: Label = UiStyle.label(definition.label, 16, UiStyle.TEXT_MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(caption)
	_clock_text = UiStyle.label("", 22)
	line.add_child(_clock_text)
	_clock.min_value = definition.minimum
	_clock.max_value = definition.maximum
	_clock.step = definition.step
	_clock.value_changed.connect(_on_clock_moved)
	_clock_box.add_child(_clock)
	SettingRow.highlight(_clock, caption)
	_speeds = Segments.create(_SPEEDS)
	_speeds.chosen.connect(func(index: int) -> void: Settings.change(SettingKeys.TIME_SPEED, index))
	_clock_box.add_child(UiStyle.label("Zeitablauf", 16, UiStyle.TEXT_MUTED))
	_clock_box.add_child(_speeds)


## Im Liniendienst bestimmt der Fahrplan die Uhrzeit.
func show_clock(is_shown: bool) -> void:
	_clock_box.visible = is_shown
	refresh()


func refresh() -> void:
	tiles[Settings.get_int(SettingKeys.WEATHER)].set_pressed_no_signal(true)
	_seasons.select(Settings.get_int(SettingKeys.SEASON))
	_speeds.select(Settings.get_int(SettingKeys.TIME_SPEED))
	_clock.set_value_no_signal(Atmosphere.hours)
	_clock_text.text = Atmosphere.clock_text()


func _on_clock_moved(value: float) -> void:
	Settings.change(SettingKeys.START_HOUR, value)
	# Die gewählte Zeit gilt auch, wenn sie der gespeicherten Startzeit gleicht.
	Atmosphere.hours = value
	_clock_text.text = Atmosphere.clock_text()


func first_focus() -> Control:
	return tiles[Settings.get_int(SettingKeys.WEATHER)]
