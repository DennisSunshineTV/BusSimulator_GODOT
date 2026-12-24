class_name SettingKeys
extends RefCounted
## Schlüssel und Definitionen aller Einstellungen an zentraler Stelle.

const WINDOW_MODE: StringName = &"display/window_mode"
const VSYNC: StringName = &"display/vsync"
const FPS_LIMIT: StringName = &"display/fps_limit"
const GRAPHICS_PROFILE: StringName = &"graphics/profile"
const RENDER_SCALE: StringName = &"graphics/render_scale"
const START_HOUR: StringName = &"world/start_hour"
const SEASON: StringName = &"world/season"
const WEATHER: StringName = &"world/weather"
const TIME_SPEED: StringName = &"world/time_speed"
const STEER_DEADZONE: StringName = &"controls/steer_deadzone"
const STEER_SENSITIVITY: StringName = &"controls/steer_sensitivity"
const STEER_SMOOTHING: StringName = &"controls/steer_smoothing"
const PEDAL_DEADZONE: StringName = &"controls/pedal_deadzone"
const PEDAL_SENSITIVITY: StringName = &"controls/pedal_sensitivity"
const PEDAL_SMOOTHING: StringName = &"controls/pedal_smoothing"
const KEY_STEER_SPEED: StringName = &"controls/key_steer_speed"
const KEY_PEDAL_SPEED: StringName = &"controls/key_pedal_speed"
const LOOK_DEADZONE: StringName = &"controls/look_deadzone"
const LOOK_SPEED: StringName = &"controls/look_speed"
const MOUSE_SENSITIVITY: StringName = &"controls/mouse_sensitivity"
const INVERT_LOOK: StringName = &"controls/invert_look"

## Einstellungen des Steuerungsmenüs in Anzeigereihenfolge.
const STEERING: Array[StringName] = [STEER_DEADZONE, STEER_SENSITIVITY, STEER_SMOOTHING, KEY_STEER_SPEED]
const PEDALS: Array[StringName] = [PEDAL_DEADZONE, PEDAL_SENSITIVITY, PEDAL_SMOOTHING, KEY_PEDAL_SPEED]
const LOOK: Array[StringName] = [MOUSE_SENSITIVITY, LOOK_SPEED, LOOK_DEADZONE, INVERT_LOOK]


static func create_definitions() -> Array[SettingDefinition]:
	var result: Array[SettingDefinition] = _display()
	result.append_array(_world())
	result.append_array(_controls())
	for action: InputAction in InputActions.all():
		if action.is_configurable():
			result.append(SettingDefinition.text(
				action.setting(), action.label, InputAction.encode(action.defaults)
			))
	return result


static func _display() -> Array[SettingDefinition]:
	return [
		SettingDefinition.choice(
			WINDOW_MODE, "Fenstermodus", 0, ["Fenster", "Randloses Vollbild", "Exklusives Vollbild"]
		),
		SettingDefinition.choice(VSYNC, "VSync", 1, ["Aus", "Ein", "Adaptiv", "Mailbox"]),
		SettingDefinition.integer(FPS_LIMIT, "Bildratenlimit (0 = aus)", 0, 0, 360),
		SettingDefinition.choice(
			GRAPHICS_PROFILE,
			"Grafikqualität",
			0,
			["Automatisch", "Niedrig", "Mittel", "Hoch", "Ultra"]
		),
		SettingDefinition.decimal(RENDER_SCALE, "Auflösungsskalierung", 1.0, 0.5, 1.5, 0.05),
	]


static func _world() -> Array[SettingDefinition]:
	return [
		SettingDefinition.decimal(START_HOUR, "Uhrzeit", 15.0, 0.0, 23.75, 0.25).described("Uhr", ""),
		SettingDefinition.choice(SEASON, "Jahreszeit", Season.Id.SUMMER, Season.NAMES),
		SettingDefinition.choice(
			WEATHER, "Wetter", 0, PackedStringArray(["Wechselhaft"]) + Weather.NAMES
		),
		SettingDefinition.choice(
			TIME_SPEED, "Zeitablauf", 3, ["Angehalten", "Echtzeit", "5-fach", "15-fach", "60-fach"]
		),
	]


static func _controls() -> Array[SettingDefinition]:
	return [
		SettingDefinition.decimal(STEER_DEADZONE, "Totzone", 0.08, 0.0, 0.4, 0.01).described(
			"%", "Stickweg um die Mitte, der noch nicht lenkt. Höher stellen, wenn der Bus von selbst zieht."
		),
		SettingDefinition.decimal(STEER_SENSITIVITY, "Empfindlichkeit", 1.0, 0.5, 2.0, 0.05).described(
			"%", "Höher: lenkt schon bei kleinem Ausschlag kräftig. Niedriger: feiner um die Mitte."
		),
		SettingDefinition.decimal(STEER_SMOOTHING, "Glättung", 0.08, 0.0, 0.5, 0.01).described(
			"s", "So lange braucht die Lenkung, um dem Stick weich zu folgen."
		),
		SettingDefinition.decimal(KEY_STEER_SPEED, "Lenktempo mit Tasten", 1.0, 0.4, 2.0, 0.05).described(
			"%", "Wie schnell der Lenkwunsch beim Halten einer Taste wächst."
		),
		SettingDefinition.decimal(PEDAL_DEADZONE, "Totzone", 0.04, 0.0, 0.4, 0.01).described(
			"%", "Pedalweg, der noch nichts bewirkt."
		),
		SettingDefinition.decimal(PEDAL_SENSITIVITY, "Empfindlichkeit", 1.0, 0.5, 2.0, 0.05).described(
			"%", "Höher: Gas und Bremse greifen früher. Niedriger: besser dosierbar."
		),
		SettingDefinition.decimal(PEDAL_SMOOTHING, "Glättung", 0.06, 0.0, 0.5, 0.01).described(
			"s", "So lange brauchen Gas und Bremse, um dem Auslöser weich zu folgen."
		),
		SettingDefinition.decimal(KEY_PEDAL_SPEED, "Pedaltempo mit Tasten", 1.0, 0.4, 2.0, 0.05).described(
			"%", "Wie schnell Gas und Bremse beim Halten einer Taste kommen."
		),
		SettingDefinition.decimal(MOUSE_SENSITIVITY, "Mausempfindlichkeit", 1.0, 0.2, 3.0, 0.05).described(
			"%", "Tempo beim Umsehen mit der Maus."
		),
		SettingDefinition.decimal(LOOK_SPEED, "Blicktempo mit Stick und Tasten", 1.0, 0.3, 2.5, 0.05).described(
			"%", "Tempo beim Umsehen mit dem rechten Stick."
		),
		SettingDefinition.decimal(LOOK_DEADZONE, "Totzone des Blicksticks", 0.12, 0.0, 0.4, 0.01).described(
			"%", "Stickweg um die Mitte, der den Blick noch nicht bewegt."
		),
		SettingDefinition.boolean(INVERT_LOOK, "Blick oben und unten vertauschen", false).described(
			"", "Gilt für Maus und Stick."
		),
	]
