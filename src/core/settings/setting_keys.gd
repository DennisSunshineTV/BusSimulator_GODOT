class_name SettingKeys
extends RefCounted
## Schlüssel und Definitionen aller Einstellungen an zentraler Stelle.

const WINDOW_MODE: StringName = &"display/window_mode"
const VSYNC: StringName = &"display/vsync"
const FPS_LIMIT: StringName = &"display/fps_limit"
const GRAPHICS_PROFILE: StringName = &"graphics/profile"
const RENDER_SCALE: StringName = &"graphics/render_scale"
const FIELD_OF_VIEW: StringName = &"display/field_of_view"
const HUD_SCALE: StringName = &"interface/hud_scale"
const SHOW_MAP: StringName = &"interface/show_map"
const MAP_NORTH_UP: StringName = &"interface/map_north_up"
const STOP_ASSIST: StringName = &"interface/stop_assist"
const HINTS: StringName = &"interface/hints"
const VOLUME: StringName = &"sound/volume"
const VEHICLE_VOLUME: StringName = &"sound/vehicle"
const SURROUNDINGS_VOLUME: StringName = &"sound/surroundings"
const VOICES_VOLUME: StringName = &"sound/voices"
const INTERFACE_VOLUME: StringName = &"sound/interface"
const ANNOUNCEMENTS: StringName = &"sound/announcements"
const MUTE_IN_BACKGROUND: StringName = &"sound/mute_in_background"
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
const KEY_STEER_RETURN: StringName = &"controls/key_steer_return"
const KEY_PEDAL_SPEED: StringName = &"controls/key_pedal_speed"
const LOOK_DEADZONE: StringName = &"controls/look_deadzone"
const LOOK_SPEED: StringName = &"controls/look_speed"
const MOUSE_SENSITIVITY: StringName = &"controls/mouse_sensitivity"
const INVERT_LOOK: StringName = &"controls/invert_look"

## Einstellungen je Menüseite in Anzeigereihenfolge.
const GRAPHICS: Array[StringName] = [GRAPHICS_PROFILE, RENDER_SCALE, WINDOW_MODE, VSYNC, FPS_LIMIT]
const INTERFACE: Array[StringName] = [HUD_SCALE, SHOW_MAP, MAP_NORTH_UP, STOP_ASSIST, HINTS, FIELD_OF_VIEW]
const SOUND: Array[StringName] = [
	VOLUME, VEHICLE_VOLUME, SURROUNDINGS_VOLUME, VOICES_VOLUME, INTERFACE_VOLUME, ANNOUNCEMENTS,
	MUTE_IN_BACKGROUND,
]
const STEERING: Array[StringName] = [
	STEER_DEADZONE, STEER_SENSITIVITY, STEER_SMOOTHING, KEY_STEER_SPEED, KEY_STEER_RETURN
]
const PEDALS: Array[StringName] = [PEDAL_DEADZONE, PEDAL_SENSITIVITY, PEDAL_SMOOTHING, KEY_PEDAL_SPEED]
const LOOK: Array[StringName] = [MOUSE_SENSITIVITY, LOOK_SPEED, LOOK_DEADZONE, INVERT_LOOK]


static func create_definitions() -> Array[SettingDefinition]:
	var result: Array[SettingDefinition] = _display()
	result.append_array(_interface())
	result.append_array(_sound())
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
			WINDOW_MODE, "Fenster", 0, ["Fenster", "Randlos", "Vollbild"]
		).described("", "Randlos lässt andere Programme erreichbar, Vollbild ist etwas schneller."),
		SettingDefinition.choice(VSYNC, "Bildsynchronisation", 1, ["Aus", "Ein", "Adaptiv", "Mailbox"]).described(
			"", "Verhindert zerrissene Bilder. Mailbox reagiert schneller, braucht aber mehr Leistung."
		),
		SettingDefinition.integer(FPS_LIMIT, "Höchste Bildrate", 0, 0, 360).described(
			"fps", "Eine Grenze spart Strom und hält den Rechner leise."
		),
		SettingDefinition.choice(
			GRAPHICS_PROFILE,
			"Grafikqualität",
			0,
			["Auto", "Niedrig", "Mittel", "Hoch", "Ultra"]
		).described("", "Bestimmt Sichtweite, Schatten, Spiegelungen und Pflanzendichte. Auto richtet sich nach der Grafikkarte."),
		SettingDefinition.decimal(RENDER_SCALE, "Auflösung der Spielwelt", 1.0, 0.5, 1.5, 0.05).described(
			"%", "Unter 100 % läuft das Spiel flüssiger, darüber wird das Bild ruhiger."
		),
	]


static func _interface() -> Array[SettingDefinition]:
	return [
		SettingDefinition.decimal(HUD_SCALE, "Größe der Fahranzeige", 1.0, 0.7, 1.4, 0.05).described(
			"%", "Tempo, Karte und Fahrplan während der Fahrt."
		),
		SettingDefinition.boolean(SHOW_MAP, "Karte", true).described(
			"", "Kleine Karte unten links. Die große Übersicht bleibt per Taste erreichbar."
		),
		SettingDefinition.boolean(MAP_NORTH_UP, "Karte nach Norden ausrichten", false).described(
			"", "Aus: Die Karte dreht sich mit, die Fahrtrichtung zeigt nach oben."
		),
		SettingDefinition.boolean(STOP_ASSIST, "Haltehilfe", true).described(
			"", "Zeigt vor Haltestellen den Abstand zum Haltepunkt und zum Bordstein."
		),
		SettingDefinition.boolean(HINTS, "Bedienhinweise", true).described(
			"", "Nennt im Stand den nächsten Handgriff mit seiner Taste."
		),
		SettingDefinition.decimal(FIELD_OF_VIEW, "Sichtfeld des Fahrers", 68.0, 55.0, 90.0, 1.0).described(
			"°", "Weiter zeigt mehr Straße und Spiegel, enger zeigt Entferntes größer."
		),
	]


static func _sound() -> Array[SettingDefinition]:
	return [
		SettingDefinition.decimal(VOLUME, "Gesamtlautstärke", 0.8, 0.0, 1.0, 0.05).described(
			"%", "Gilt für alles. Bei 0 % ist das Spiel stumm."
		),
		SettingDefinition.decimal(VEHICLE_VOLUME, "Bus", 0.8, 0.0, 1.0, 0.05).described(
			"%", "Motor, Reifen, Bremsen, Türen und Schalter."
		),
		SettingDefinition.decimal(SURROUNDINGS_VOLUME, "Umgebung", 0.8, 0.0, 1.0, 0.05).described(
			"%", "Regen, Wind, Vögel, Glocken und ferner Verkehr."
		),
		SettingDefinition.decimal(VOICES_VOLUME, "Ansagen und Fahrgäste", 0.8, 0.0, 1.0, 0.05).described(
			"%", "Gong, gesprochene Haltestellen und Gespräche im Bus."
		),
		SettingDefinition.decimal(INTERFACE_VOLUME, "Menü", 0.5, 0.0, 1.0, 0.05).described(
			"%", "Klicken der Schaltflächen."
		),
		SettingDefinition.boolean(ANNOUNCEMENTS, "Haltestellen ansagen", true).described(
			"", "Spricht mit der deutschen Stimme von Windows. Ohne eine solche Stimme bleibt es beim Gong."
		),
		SettingDefinition.boolean(MUTE_IN_BACKGROUND, "Stumm im Hintergrund", true).described(
			"", "Schaltet den Ton ab, solange ein anderes Programm im Vordergrund ist."
		),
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
			"s", "Höher: Die Lenkung folgt dem Stick weicher."
		),
		SettingDefinition.decimal(KEY_STEER_SPEED, "Lenktempo mit Tasten", 1.0, 0.4, 2.0, 0.05).described(
			"%", "So schnell schlägt eine gehaltene Taste ein."
		),
		SettingDefinition.decimal(KEY_STEER_RETURN, "Rücklauf mit Tasten", 2.6, 0.4, 6.0, 0.1).described(
			"s", "So lange drehen losgelassene Räder aus vollem Einschlag zurück. Beim Fahren geht es schneller."
		),
		SettingDefinition.decimal(PEDAL_DEADZONE, "Totzone", 0.04, 0.0, 0.4, 0.01).described(
			"%", "Pedalweg, der noch nichts bewirkt."
		),
		SettingDefinition.decimal(PEDAL_SENSITIVITY, "Empfindlichkeit", 1.0, 0.5, 2.0, 0.05).described(
			"%", "Höher: Gas und Bremse greifen früher. Niedriger: besser dosierbar."
		),
		SettingDefinition.decimal(PEDAL_SMOOTHING, "Glättung", 0.06, 0.0, 0.5, 0.01).described(
			"s", "Höher: Die Pedale folgen dem Auslöser weicher."
		),
		SettingDefinition.decimal(KEY_PEDAL_SPEED, "Pedaltempo mit Tasten", 1.0, 0.4, 2.0, 0.05).described(
			"%", "So schnell tritt eine gehaltene Taste das Pedal."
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
