class_name HelpPanel
extends PanelContainer
## Übersicht aller Tasten oder Knöpfe mit der aktuellen Belegung.

const _COLUMNS: int = 2

var _grid: GridContainer = GridContainer.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiStyle.flat(Color(UiStyle.BACKGROUND, 0.9), 16, 30.0))
	visible = false


func _ready() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	add_child(column)
	column.add_child(UiStyle.label("Bedienung", 28, UiStyle.TEXT, UiStyle.Weight.LIGHT))
	_grid.columns = _COLUMNS
	_grid.add_theme_constant_override("h_separation", 44)
	_grid.add_theme_constant_override("v_separation", 9)
	column.add_child(_grid)
	_fill()
	Bindings.changed.connect(_fill)
	Bindings.device_changed.connect(_fill)


func _fill() -> void:
	for old: Node in _grid.get_children():
		old.free()
	var all: Array[Array] = entries()
	var half: int = ceili(all.size() / float(_COLUMNS))
	for row: int in half:
		for index: int in [row, row + half] as Array[int]:
			if index < all.size():
				var text: String = all[index][0]
				var actions: Array[StringName] = []
				actions.assign(all[index][1] as Array)
				_grid.add_child(KeyCap.create(text, actions))
	reset_size()


## Beschreibung und Aktionen in der Reihenfolge der Hilfe.
static func entries() -> Array[Array]:
	return [
		["Gas / Bremse", [InputActions.THROTTLE, InputActions.BRAKE]],
		["Lenken", [InputActions.STEER_LEFT, InputActions.STEER_RIGHT]],
		[
			"Vorwärts / Neutral / Rückwärts",
			[InputActions.GEAR_DRIVE, InputActions.GEAR_NEUTRAL, InputActions.GEAR_REVERSE],
		],
		["Feststellbremse", [InputActions.PARKING_BRAKE]],
		["Haltestellenbremse", [InputActions.STOP_BRAKE]],
		["Alle Türen", [InputActions.ALL_DOORS]],
		["Einzelne Türen", [InputActions.DOORS[0], InputActions.DOORS[1], InputActions.DOORS[2]]],
		["Einstiegsseite absenken", [InputActions.KNEEL]],
		["Hupe", [InputActions.HORN]],
		["Blinker links / rechts", [InputActions.INDICATOR_LEFT, InputActions.INDICATOR_RIGHT]],
		["Warnblinker", [InputActions.HAZARD]],
		["Abblendlicht / Innenlicht", [InputActions.LOW_BEAM, InputActions.CABIN_LIGHT]],
		["Scheibenwischer", [InputActions.WIPERS]],
		["Aus- und einsteigen", [InputActions.LEAVE_BUS]],
		["Fahrersicht / Außensicht", [InputActions.SWITCH_VIEW]],
		["Karte vergrößern", [InputActions.TOGGLE_MAP]],
		["Bus auf die Straße stellen", [InputActions.RESET_BUS]],
		["Pause", [InputActions.PAUSE]],
		["Diese Hilfe", [InputActions.HELP]],
	]
