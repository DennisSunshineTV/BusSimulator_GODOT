class_name ConditionsTag
extends PanelContainer
## Uhrzeit, Temperatur und Wetter bei freier Fahrt.

const _SECONDS: float = 0.5

var _sky: Glyph = Glyph.create(Glyph.Kind.SUN, 28.0)
var _clock: Label
var _air: Label
var _age: float = _SECONDS


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiStyle.flat(UiStyle.PANEL, 14, 14.0))
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	add_child(line)
	line.add_child(_sky)
	_clock = UiStyle.label("", 24)
	line.add_child(_clock)
	_air = UiStyle.label("", 18, UiStyle.TEXT_MUTED)
	line.add_child(_air)


func _process(delta: float) -> void:
	_age += delta
	if _age < _SECONDS:
		return
	_age = 0.0
	_sky.change(Glyph.of_weather(Atmosphere.kind), UiStyle.TEXT)
	_clock.text = Atmosphere.clock_text()
	_air.text = "%d °C" % roundi(Atmosphere.temperature())
