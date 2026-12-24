class_name InputActions
extends RefCounted
## Zentrale Definition der Eingabeaktionen und ihrer Standardbelegung.
##
## Tasten sind als physische Position hinterlegt: WASD liegt auf jeder
## Tastatur an derselben Stelle, unabhängig vom Layout.

const TOGGLE_FULLSCREEN: StringName = &"app_toggle_fullscreen"
const SCREENSHOT: StringName = &"app_screenshot"
const TOGGLE_OVERLAY: StringName = &"dev_toggle_overlay"
const NEXT_PROFILE: StringName = &"dev_next_profile"
const CAMERA_FORWARD: StringName = &"free_camera_forward"
const CAMERA_BACK: StringName = &"free_camera_back"
const CAMERA_LEFT: StringName = &"free_camera_left"
const CAMERA_RIGHT: StringName = &"free_camera_right"
const CAMERA_UP: StringName = &"free_camera_up"
const CAMERA_DOWN: StringName = &"free_camera_down"
const CAMERA_FAST: StringName = &"free_camera_fast"
const SUN_EARLIER: StringName = &"lookdev_sun_earlier"
const SUN_LATER: StringName = &"lookdev_sun_later"
const TOGGLE_FREE_CAMERA: StringName = &"dev_toggle_free_camera"
const PAUSE: StringName = &"game_pause"
const HELP: StringName = &"game_help"
const RESET_BUS: StringName = &"game_reset_bus"
const SWITCH_VIEW: StringName = &"game_switch_view"
const THROTTLE: StringName = &"bus_throttle"
const BRAKE: StringName = &"bus_brake"
const STEER_LEFT: StringName = &"bus_steer_left"
const STEER_RIGHT: StringName = &"bus_steer_right"
const PARKING_BRAKE: StringName = &"bus_parking_brake"
const STOP_BRAKE: StringName = &"bus_stop_brake"
const GEAR_DRIVE: StringName = &"bus_gear_drive"
const GEAR_NEUTRAL: StringName = &"bus_gear_neutral"
const GEAR_REVERSE: StringName = &"bus_gear_reverse"
const INDICATOR_LEFT: StringName = &"bus_indicator_left"
const INDICATOR_RIGHT: StringName = &"bus_indicator_right"
const HAZARD: StringName = &"bus_hazard"
const LOW_BEAM: StringName = &"bus_low_beam"
const CABIN_LIGHT: StringName = &"bus_cabin_light"
const KNEEL: StringName = &"bus_kneel"
const ALL_DOORS: StringName = &"bus_all_doors"
const DOORS: Array[StringName] = [
	&"bus_door_1", &"bus_door_2", &"bus_door_3", &"bus_door_4", &"bus_door_5",
]

const _DEFAULT_KEYS: Dictionary[StringName, Key] = {
	TOGGLE_FULLSCREEN: KEY_F11,
	SCREENSHOT: KEY_F12,
	TOGGLE_OVERLAY: KEY_F3,
	NEXT_PROFILE: KEY_F4,
	CAMERA_FORWARD: KEY_W,
	CAMERA_BACK: KEY_S,
	CAMERA_LEFT: KEY_A,
	CAMERA_RIGHT: KEY_D,
	CAMERA_UP: KEY_E,
	CAMERA_DOWN: KEY_Q,
	CAMERA_FAST: KEY_SHIFT,
	SUN_EARLIER: KEY_LEFT,
	SUN_LATER: KEY_RIGHT,
	TOGGLE_FREE_CAMERA: KEY_F5,
	PAUSE: KEY_ESCAPE,
	HELP: KEY_F1,
	RESET_BUS: KEY_BACKSPACE,
	SWITCH_VIEW: KEY_C,
	THROTTLE: KEY_W,
	BRAKE: KEY_S,
	STEER_LEFT: KEY_A,
	STEER_RIGHT: KEY_D,
	PARKING_BRAKE: KEY_SPACE,
	STOP_BRAKE: KEY_B,
	GEAR_DRIVE: KEY_F,
	GEAR_NEUTRAL: KEY_N,
	GEAR_REVERSE: KEY_R,
	INDICATOR_LEFT: KEY_Q,
	INDICATOR_RIGHT: KEY_E,
	HAZARD: KEY_H,
	LOW_BEAM: KEY_L,
	CABIN_LIGHT: KEY_I,
	KNEEL: KEY_K,
	ALL_DOORS: KEY_T,
	&"bus_door_1": KEY_1,
	&"bus_door_2": KEY_2,
	&"bus_door_3": KEY_3,
	&"bus_door_4": KEY_4,
	&"bus_door_5": KEY_5,
}


static func register_defaults() -> void:
	for action: StringName in _DEFAULT_KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = _DEFAULT_KEYS[action]
		InputMap.action_add_event(action, event)
