class_name InputAction
extends RefCounted
## Beschreibung einer Aktion: Name, Gruppe im Menü und Standardbelegung.

enum Group { DRIVING, EQUIPMENT, VIEW, PROGRAM, INTERNAL }
## Plätze je Aktion: zwei für Tastatur und Maus, einer für das Gamepad.
enum Slot { KEY, KEY_ALTERNATIVE, PAD }

const _SEPARATOR: String = "|"

var id: StringName
var label: String
var group: Group
## Stufenlos bedienbar, etwa Pedal oder Lenkung.
var is_analog: bool = false
## Taste, die sich nicht ändern lässt.
var is_key_fixed: bool = false
var defaults: Array[InputBinding] = [null, null, null]


static func create(
	p_id: StringName, p_label: String, p_group: Group, key: Key,
	pad: InputBinding = null, alternative: Key = KEY_NONE
) -> InputAction:
	var action: InputAction = InputAction.new()
	action.id = p_id
	action.label = p_label
	action.group = p_group
	if key != KEY_NONE:
		action.defaults[Slot.KEY] = InputBinding.key(key)
	if alternative != KEY_NONE:
		action.defaults[Slot.KEY_ALTERNATIVE] = InputBinding.key(alternative)
	action.defaults[Slot.PAD] = pad
	return action


func analog() -> InputAction:
	is_analog = true
	return self


func fixed() -> InputAction:
	is_key_fixed = true
	return self


func is_configurable() -> bool:
	return group != Group.INTERNAL


## Schlüssel in den Einstellungen.
func setting() -> StringName:
	return StringName("bindings/%s" % id)


static func accepts(slot: Slot, binding: InputBinding) -> bool:
	return binding.is_gamepad() == (slot == Slot.PAD)


static func encode(bindings: Array[InputBinding]) -> String:
	var parts: PackedStringArray = []
	for binding: InputBinding in bindings:
		parts.append("" if binding == null else binding.to_text())
	return _SEPARATOR.join(parts)


## Leere Plätze bleiben leer; unlesbare Einträge fallen auf den Standard zurück.
func decode(text: String) -> Array[InputBinding]:
	var parts: PackedStringArray = text.split(_SEPARATOR)
	var result: Array[InputBinding] = defaults.duplicate()
	if parts.size() != defaults.size():
		return result
	for slot: int in parts.size():
		if parts[slot].is_empty():
			result[slot] = null
			continue
		var binding: InputBinding = InputBinding.parse(parts[slot])
		if binding != null and accepts(slot as Slot, binding):
			result[slot] = binding
	if is_key_fixed:
		result[Slot.KEY] = defaults[Slot.KEY]
	return result
