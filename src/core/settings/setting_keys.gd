class_name SettingKeys
extends RefCounted
## Schlüssel und Definitionen aller Einstellungen an zentraler Stelle.

const WINDOW_MODE: StringName = &"display/window_mode"
const VSYNC: StringName = &"display/vsync"
const FPS_LIMIT: StringName = &"display/fps_limit"
const GRAPHICS_PROFILE: StringName = &"graphics/profile"
const RENDER_SCALE: StringName = &"graphics/render_scale"


static func create_definitions() -> Array[SettingDefinition]:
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
