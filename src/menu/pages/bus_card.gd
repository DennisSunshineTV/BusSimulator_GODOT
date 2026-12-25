class_name BusCard
extends ChoiceCard
## Karte eines Bustyps. Rechts steht die Türzahl; gibt es den Bus in mehreren Ausführungen,
## schalten ein Klick darauf oder links und rechts zwischen ihnen um.

signal chosen(which: BusSpec.Id)

const _HEIGHT: float = 80.0
const _DOORS_WIDTH: float = 170.0
const _EDGE: float = 14.0

var _versions: Array[BusSpec] = []
var _index: int = 0
var _doors: Segments
## Bild der letzten Umschaltung; ein Stick meldet je Bild mehrere Werte.
var _switched_in: int = -1


func _init(versions: Array[BusSpec]) -> void:
	super()
	_versions = versions
	has_arrow = false
	custom_minimum_size.y = _HEIGHT
	reserve = _EDGE + _DOORS_WIDTH + 8.0
	if versions.size() > 1:
		_add_doors()
	# Mit Gamepad und Pfeiltasten wechselt der Bus schon beim Durchgehen.
	focus_entered.connect(_report)
	pressed.connect(_report)
	_refresh()


func _add_doors() -> void:
	var texts: PackedStringArray = []
	for version: BusSpec in _versions:
		texts.append(_doors_of(version))
	_doors = Segments.create(texts)
	for button: Button in _doors.buttons:
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 16)
	_doors.mouse_filter = Control.MOUSE_FILTER_PASS
	_doors.chosen.connect(_switch)
	add_child(_doors)
	_doors.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_doors.grow_vertical = Control.GROW_DIRECTION_BOTH
	_doors.offset_left = -_EDGE - _DOORS_WIDTH
	_doors.offset_right = -_EDGE


static func _doors_of(version: BusSpec) -> String:
	return "%d Türen" % version.doors.size()


## Zeigt die Ausführung [param which] als gewählt.
func select(which: BusSpec.Id) -> void:
	for index: int in _versions.size():
		if _versions[index].id == which:
			_index = index
	button_pressed = true
	_refresh()


func _refresh() -> void:
	var version: BusSpec = _versions[_index]
	if _doors != null:
		_doors.select(_index)
	show_choice(version.display_name, "%s   ·   %s" % [BusPage.length_of(version), BusPage.places_of(version)])


func _switch(index: int) -> void:
	_index = index
	_refresh()
	grab_focus()
	_report()


func _report() -> void:
	chosen.emit(_versions[_index].id)


func _gui_input(event: InputEvent) -> void:
	var step: int = (
		int(event.is_action_pressed(&"ui_right", true)) - int(event.is_action_pressed(&"ui_left", true))
	)
	if step == 0:
		return
	if event.is_echo() or _switched_in == Engine.get_process_frames():
		accept_event()
	elif _index + step >= 0 and _index + step < _versions.size():
		_switched_in = Engine.get_process_frames()
		_switch(_index + step)
		accept_event()


func _draw() -> void:
	super()
	if _doors == null:
		const TEXT: int = 16
		var place: Vector2 = Vector2(size.x - _EDGE - _DOORS_WIDTH, (size.y - UiStyle.height_of(TEXT)) * 0.5)
		UiStyle.write(
			self, _doors_of(_versions[0]), place, _DOORS_WIDTH, TEXT, UiStyle.TEXT_MUTED, UiStyle.Weight.REGULAR,
			HORIZONTAL_ALIGNMENT_CENTER
		)
