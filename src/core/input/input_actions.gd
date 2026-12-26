class_name InputActions
extends RefCounted
## Zentrale Definition der Eingabeaktionen und ihrer Standardbelegung.
## Belegen und Speichern übernimmt der Autoload [code]Bindings[/code].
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
const TOGGLE_MAP: StringName = &"game_toggle_map"
const LOOK_LEFT: StringName = &"game_look_left"
const LOOK_RIGHT: StringName = &"game_look_right"
const LOOK_UP: StringName = &"game_look_up"
const LOOK_DOWN: StringName = &"game_look_down"
const LOOK_CENTER: StringName = &"game_look_center"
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
const HORN: StringName = &"bus_horn"
const LOW_BEAM: StringName = &"bus_low_beam"
const CABIN_LIGHT: StringName = &"bus_cabin_light"
const WIPERS: StringName = &"bus_wipers"
const KNEEL: StringName = &"bus_kneel"
const ALL_DOORS: StringName = &"bus_all_doors"
const LEAVE_BUS: StringName = &"walk_leave_bus"
const WALK_FORWARD: StringName = &"walk_forward"
const WALK_BACK: StringName = &"walk_back"
const WALK_LEFT: StringName = &"walk_left"
const WALK_RIGHT: StringName = &"walk_right"
const WALK_FAST: StringName = &"walk_fast"
const DOORS: Array[StringName] = [
	&"bus_door_1", &"bus_door_2", &"bus_door_3", &"bus_door_4", &"bus_door_5",
]

static var _all: Array[InputAction] = []


## Alle Aktionen in der Reihenfolge des Menüs.
static func all() -> Array[InputAction]:
	if _all.is_empty():
		_all = _create()
	return _all


static func find(id: StringName) -> InputAction:
	for action: InputAction in all():
		if action.id == id:
			return action
	return null


## Ob [param event] die Aktion gerade auslöst. Eine Achse meldet laufend Werte und
## zählt nur beim Überschreiten der Schwelle.
static func is_triggered(event: InputEvent, action: StringName) -> bool:
	if event is InputEventJoypadMotion:
		return Input.is_action_just_pressed_by_event(action, event)
	return event.is_action_pressed(action)


## Aktion, die nur Tasten und Knöpfe enthält.
static func digital_of(action: StringName) -> StringName:
	return StringName("%s.digital" % action)


## Aktion, die nur Achsen enthält.
static func axis_of(action: StringName) -> StringName:
	return StringName("%s.axis" % action)


static func _create() -> Array[InputAction]:
	var list: Array[InputAction] = []
	_add(
		list, THROTTLE, "Gas", InputAction.Group.DRIVING, KEY_W,
		InputBinding.axis(JOY_AXIS_TRIGGER_RIGHT, 1), KEY_UP
	).analog()
	_add(
		list, BRAKE, "Bremse", InputAction.Group.DRIVING, KEY_S,
		InputBinding.axis(JOY_AXIS_TRIGGER_LEFT, 1), KEY_DOWN
	).analog()
	_add(
		list, STEER_LEFT, "Nach links lenken", InputAction.Group.DRIVING, KEY_A,
		InputBinding.axis(JOY_AXIS_LEFT_X, -1), KEY_LEFT
	).analog()
	_add(
		list, STEER_RIGHT, "Nach rechts lenken", InputAction.Group.DRIVING, KEY_D,
		InputBinding.axis(JOY_AXIS_LEFT_X, 1), KEY_RIGHT
	).analog()
	_add(
		list, GEAR_DRIVE, "Fahrstufe vorwärts", InputAction.Group.DRIVING, KEY_F,
		InputBinding.pad(JOY_BUTTON_DPAD_UP)
	)
	_add(
		list, GEAR_NEUTRAL, "Fahrstufe neutral", InputAction.Group.DRIVING, KEY_N,
		InputBinding.pad(JOY_BUTTON_DPAD_LEFT)
	)
	_add(
		list, GEAR_REVERSE, "Fahrstufe rückwärts", InputAction.Group.DRIVING, KEY_R,
		InputBinding.pad(JOY_BUTTON_DPAD_DOWN)
	)
	_add(
		list, PARKING_BRAKE, "Feststellbremse", InputAction.Group.DRIVING, KEY_SPACE,
		InputBinding.pad(JOY_BUTTON_B)
	)
	_add(
		list, STOP_BRAKE, "Haltestellenbremse", InputAction.Group.DRIVING, KEY_B,
		InputBinding.pad(JOY_BUTTON_X)
	)
	_add(list, RESET_BUS, "Bus auf die Straße stellen", InputAction.Group.DRIVING, KEY_BACKSPACE)
	_add(
		list, INDICATOR_LEFT, "Blinker links", InputAction.Group.EQUIPMENT, KEY_Q,
		InputBinding.pad(JOY_BUTTON_LEFT_SHOULDER)
	)
	_add(
		list, INDICATOR_RIGHT, "Blinker rechts", InputAction.Group.EQUIPMENT, KEY_E,
		InputBinding.pad(JOY_BUTTON_RIGHT_SHOULDER)
	)
	_add(
		list, HAZARD, "Warnblinker", InputAction.Group.EQUIPMENT, KEY_H,
		InputBinding.pad(JOY_BUTTON_BACK)
	)
	_add(list, HORN, "Hupe", InputAction.Group.EQUIPMENT, KEY_G)
	_add(
		list, LOW_BEAM, "Abblendlicht", InputAction.Group.EQUIPMENT, KEY_L,
		InputBinding.pad(JOY_BUTTON_LEFT_STICK)
	)
	_add(list, CABIN_LIGHT, "Innenlicht", InputAction.Group.EQUIPMENT, KEY_I)
	_add(list, WIPERS, "Scheibenwischer", InputAction.Group.EQUIPMENT, KEY_V)
	_add(
		list, ALL_DOORS, "Alle Türen", InputAction.Group.EQUIPMENT, KEY_T,
		InputBinding.pad(JOY_BUTTON_A)
	)
	for index: int in DOORS.size():
		_add(list, DOORS[index], "Tür %d" % (index + 1), InputAction.Group.EQUIPMENT, (KEY_1 + index) as Key)
	_add(
		list, KNEEL, "Einstiegsseite absenken", InputAction.Group.EQUIPMENT, KEY_K,
		InputBinding.pad(JOY_BUTTON_DPAD_RIGHT)
	)
	# Auf deutschen Tastaturen liegt dort das Pluszeichen, das zweite auf dem Ziffernblock.
	_add(list, LEAVE_BUS, "Aus- und einsteigen", InputAction.Group.EQUIPMENT, KEY_BRACKETRIGHT, null, KEY_KP_ADD)
	_add(
		list, SWITCH_VIEW, "Fahrersicht / Außensicht", InputAction.Group.VIEW, KEY_C,
		InputBinding.pad(JOY_BUTTON_Y)
	)
	_add(list, TOGGLE_MAP, "Karte vergrößern", InputAction.Group.VIEW, KEY_M)
	_add(
		list, LOOK_LEFT, "Nach links sehen", InputAction.Group.VIEW, KEY_KP_4,
		InputBinding.axis(JOY_AXIS_RIGHT_X, -1)
	).analog()
	_add(
		list, LOOK_RIGHT, "Nach rechts sehen", InputAction.Group.VIEW, KEY_KP_6,
		InputBinding.axis(JOY_AXIS_RIGHT_X, 1)
	).analog()
	_add(
		list, LOOK_UP, "Nach oben sehen", InputAction.Group.VIEW, KEY_KP_8,
		InputBinding.axis(JOY_AXIS_RIGHT_Y, -1)
	).analog()
	_add(
		list, LOOK_DOWN, "Nach unten sehen", InputAction.Group.VIEW, KEY_KP_2,
		InputBinding.axis(JOY_AXIS_RIGHT_Y, 1)
	).analog()
	_add(
		list, LOOK_CENTER, "Geradeaus sehen", InputAction.Group.VIEW, KEY_KP_5,
		InputBinding.pad(JOY_BUTTON_RIGHT_STICK)
	)
	_add(
		list, PAUSE, "Pause", InputAction.Group.PROGRAM, KEY_ESCAPE,
		InputBinding.pad(JOY_BUTTON_START)
	).fixed()
	_add(list, HELP, "Hilfe", InputAction.Group.PROGRAM, KEY_F1)
	_add(list, TOGGLE_FULLSCREEN, "Vollbild", InputAction.Group.PROGRAM, KEY_F11)
	_add(list, SCREENSHOT, "Bildschirmfoto", InputAction.Group.PROGRAM, KEY_F12)
	_add(list, TOGGLE_OVERLAY, "Leistungsanzeige", InputAction.Group.PROGRAM, KEY_F3)
	_add(list, NEXT_PROFILE, "Nächstes Grafikprofil", InputAction.Group.PROGRAM, KEY_F4)
	_add(list, TOGGLE_FREE_CAMERA, "Freie Kamera", InputAction.Group.PROGRAM, KEY_F5)
	_add(list, CAMERA_FORWARD, "", InputAction.Group.INTERNAL, KEY_W)
	_add(list, CAMERA_BACK, "", InputAction.Group.INTERNAL, KEY_S)
	_add(list, CAMERA_LEFT, "", InputAction.Group.INTERNAL, KEY_A)
	_add(list, CAMERA_RIGHT, "", InputAction.Group.INTERNAL, KEY_D)
	_add(list, CAMERA_UP, "", InputAction.Group.INTERNAL, KEY_E)
	_add(list, CAMERA_DOWN, "", InputAction.Group.INTERNAL, KEY_Q)
	_add(list, CAMERA_FAST, "", InputAction.Group.INTERNAL, KEY_SHIFT)
	_add(
		list, WALK_FORWARD, "", InputAction.Group.INTERNAL, KEY_W,
		InputBinding.axis(JOY_AXIS_LEFT_Y, -1), KEY_UP
	).analog()
	_add(
		list, WALK_BACK, "", InputAction.Group.INTERNAL, KEY_S,
		InputBinding.axis(JOY_AXIS_LEFT_Y, 1), KEY_DOWN
	).analog()
	_add(
		list, WALK_LEFT, "", InputAction.Group.INTERNAL, KEY_A,
		InputBinding.axis(JOY_AXIS_LEFT_X, -1), KEY_LEFT
	).analog()
	_add(
		list, WALK_RIGHT, "", InputAction.Group.INTERNAL, KEY_D,
		InputBinding.axis(JOY_AXIS_LEFT_X, 1), KEY_RIGHT
	).analog()
	_add(
		list, WALK_FAST, "", InputAction.Group.INTERNAL, KEY_SHIFT,
		InputBinding.axis(JOY_AXIS_TRIGGER_RIGHT, 1)
	)
	_add(list, SUN_EARLIER, "", InputAction.Group.INTERNAL, KEY_LEFT)
	_add(list, SUN_LATER, "", InputAction.Group.INTERNAL, KEY_RIGHT)
	return list


static func _add(
	list: Array[InputAction], id: StringName, label: String, group: InputAction.Group, key: Key,
	pad: InputBinding = null, alternative: Key = KEY_NONE
) -> InputAction:
	var action: InputAction = InputAction.create(id, label, group, key, pad, alternative)
	list.append(action)
	return action
