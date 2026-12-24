class_name ConditionsPanel
extends VBoxContainer
## Auswahl von Wetter, Jahreszeit, Uhrzeit und Zeitablauf für Haupt- und Pausenmenü.

const _CONTROL_WIDTH: float = 236.0

var _clock: HSlider = HSlider.new()
var _clock_text: Label


func _init() -> void:
	add_theme_constant_override("separation", 10)


func _ready() -> void:
	add_child(UiStyle.label("Zeit und Wetter", 20))
	add_child(SettingRow.new().setup(SettingKeys.WEATHER, _CONTROL_WIDTH))
	add_child(SettingRow.new().setup(SettingKeys.SEASON, _CONTROL_WIDTH))
	_add_clock()
	add_child(SettingRow.new().setup(SettingKeys.TIME_SPEED, _CONTROL_WIDTH))
	refresh()


## Der Regler zeigt die laufende Spielzeit, nicht die gespeicherte Startzeit.
func _add_clock() -> void:
	var definition: SettingDefinition = Settings.definition_of(SettingKeys.START_HOUR)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	add_child(line)
	var caption: Label = UiStyle.label(definition.label, 18)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(caption)
	_clock_text = UiStyle.label("", 18)
	line.add_child(_clock_text)
	_clock.min_value = definition.minimum
	_clock.max_value = definition.maximum
	_clock.step = definition.step
	_clock.custom_minimum_size.x = _CONTROL_WIDTH
	_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clock.value_changed.connect(_on_clock_moved)
	line.add_child(_clock)
	SettingRow.highlight(_clock, caption)


func refresh() -> void:
	_clock.set_value_no_signal(Atmosphere.hours)
	_clock_text.text = Atmosphere.clock_text()


func _on_clock_moved(value: float) -> void:
	Settings.change(SettingKeys.START_HOUR, value)
	# Die gewählte Zeit gilt auch, wenn sie der gespeicherten Startzeit gleicht.
	Atmosphere.hours = value
	_clock_text.text = Atmosphere.clock_text()
