class_name SkyPage
extends MenuPage
## Wetter und Jahreszeit, bei freier Fahrt auch die Uhrzeit.

var _picker: SkyPicker = SkyPicker.new()


func _init() -> void:
	super("Wetter", 510.0)
	add_child(_picker)
	Settings.changed.connect(func(_key: StringName, _value: Variant) -> void: changed.emit())


func refresh() -> void:
	_picker.show_clock(GameSession.mode == GameSession.Mode.FREE)


func first_focus() -> Control:
	return _picker.first_focus()
