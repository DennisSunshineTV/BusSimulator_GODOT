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
}


static func register_defaults() -> void:
	for action: StringName in _DEFAULT_KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = _DEFAULT_KEYS[action]
		InputMap.action_add_event(action, event)
