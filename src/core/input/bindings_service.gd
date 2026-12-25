extends Node
## Autoload [code]Bindings[/code]: überträgt die gespeicherte Belegung in die [InputMap],
## ändert sie und merkt sich, ob zuletzt Tastatur oder Gamepad benutzt wurde.

signal changed
## Tastatur und Gamepad wurden gewechselt; Beschriftungen müssen neu gelesen werden.
signal device_changed
## Das benutzte Gamepad ist nicht mehr verbunden.
signal gamepad_lost

## Ab diesem Ausschlag gilt eine Achse als gedrückter Knopf.
const AXIS_THRESHOLD: float = 0.5
## Ausschlag, ab dem ein Gamepad als benutzt gilt; darunter liegt Achsenrauschen.
const _ACTIVITY: float = 0.4

var is_gamepad_active: bool = false
var gamepad: int = 0

var _bindings: Dictionary[StringName, Array] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_add_menu_buttons()
	for action: InputAction in InputActions.all():
		_load(action)
	Settings.changed.connect(_on_setting_changed)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


## Godot belegt Bestätigen und Zurück nur auf der Tastatur.
func _add_menu_buttons() -> void:
	InputMap.action_add_event(&"ui_accept", InputBinding.pad(JOY_BUTTON_A).to_event())
	InputMap.action_add_event(&"ui_cancel", InputBinding.pad(JOY_BUTTON_B).to_event())


func of(action: StringName) -> Array[InputBinding]:
	var result: Array[InputBinding] = []
	result.assign(_bindings[action])
	return result


## Belegt einen Platz; [code]null[/code] leert ihn. Liefert die Aktion, die ihre Belegung
## dadurch verloren hat, sonst einen leeren Namen.
func assign(action: StringName, slot: InputAction.Slot, binding: InputBinding) -> StringName:
	var robbed: StringName = &""
	if binding != null:
		for other: InputAction in InputActions.all():
			if not other.is_configurable():
				continue
			var held: Array[InputBinding] = of(other.id)
			for index: int in held.size():
				if not binding.equals(held[index]) or (other.id == action and index == slot):
					continue
				if other.is_key_fixed and index == InputAction.Slot.KEY:
					return other.id
				held[index] = null
				_store(other, held)
				if other.id != action:
					robbed = other.id
	var own: Array[InputBinding] = of(action)
	own[slot] = binding
	_store(InputActions.find(action), own)
	return robbed


func reset() -> void:
	for action: InputAction in InputActions.all():
		if action.is_configurable():
			_store(action, action.defaults)


## Name des zuletzt benutzten Gamepads; leer, wenn keines verbunden ist.
func gamepad_name() -> String:
	return Input.get_joy_name(gamepad) if gamepad in Input.get_connected_joypads() else ""


func _store(action: InputAction, bindings: Array[InputBinding]) -> void:
	Settings.change(action.setting(), InputAction.encode(bindings))


func _load(action: InputAction) -> void:
	var bindings: Array[InputBinding] = action.defaults
	if action.is_configurable():
		bindings = action.decode(Settings.get_text(action.setting()))
	_bindings[action.id] = bindings
	_register(action.id, bindings)
	if action.is_analog:
		_register(InputActions.digital_of(action.id), bindings.filter(
			func(binding: InputBinding) -> bool:
				return binding != null and binding.kind != InputBinding.Kind.PAD_AXIS
		))
		_register(InputActions.axis_of(action.id), bindings.filter(
			func(binding: InputBinding) -> bool:
				return binding != null and binding.kind == InputBinding.Kind.PAD_AXIS
		))


static func _register(id: StringName, bindings: Array[InputBinding]) -> void:
	if InputMap.has_action(id):
		Input.action_release(id)
		InputMap.action_erase_events(id)
	else:
		InputMap.add_action(id, AXIS_THRESHOLD)
	for binding: InputBinding in bindings:
		if binding != null:
			InputMap.action_add_event(id, binding.to_event())


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	for action: InputAction in InputActions.all():
		if action.is_configurable() and action.setting() == key:
			_load(action)
			changed.emit()
			return


func _input(event: InputEvent) -> void:
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if event is InputEventJoypadButton or (motion != null and absf(motion.axis_value) > _ACTIVITY):
		_use_device(true, event.device)
	elif event is InputEventKey or event is InputEventMouseButton:
		_use_device(false, gamepad)


func _use_device(is_gamepad: bool, device: int) -> void:
	var is_unchanged: bool = is_gamepad == is_gamepad_active and device == gamepad
	is_gamepad_active = is_gamepad
	gamepad = device
	if not is_unchanged:
		device_changed.emit()


func _on_joy_connection_changed(device: int, is_connected_: bool) -> void:
	if not is_connected_:
		_release_all()
	if is_connected_ or device != gamepad or not is_gamepad_active:
		device_changed.emit()
		return
	_use_device(false, gamepad)
	gamepad_lost.emit()


## Ein abgezogenes Gamepad meldet nicht mehr, dass seine Pedale losgelassen sind.
static func _release_all() -> void:
	for action: InputAction in InputActions.all():
		Input.action_release(action.id)
		if action.is_analog:
			Input.action_release(InputActions.digital_of(action.id))
			Input.action_release(InputActions.axis_of(action.id))
