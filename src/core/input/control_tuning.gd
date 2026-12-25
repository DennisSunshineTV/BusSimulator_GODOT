class_name ControlTuning
extends RefCounted
## Stellt [AxisFilter] nach den Einstellungen des Spielers ein. Fahrer, Kamera und die
## Vorschau im Menü nutzen dieselben Werte.

const _STEER_EXPONENT: float = 1.6
const _PEDAL_EXPONENT: float = 1.25
const _LOOK_EXPONENT: float = 1.5
const _STEER_RATE: float = 2.4
const _STEER_COUNTER_RATE: float = 3.6
const _PEDAL_RETURN_RATE: float = 4.0
const _LOOK_RATE: float = 2.6
const _LOOK_SMOOTHING: float = 0.12


static func apply_steering(filter: AxisFilter) -> void:
	var tempo: float = Settings.get_float(SettingKeys.KEY_STEER_SPEED)
	filter.press_rate = _STEER_RATE * tempo
	filter.counter_rate = _STEER_COUNTER_RATE * tempo
	filter.release_rate = 1.0 / Settings.get_float(SettingKeys.KEY_STEER_RETURN)
	filter.deadzone = Settings.get_float(SettingKeys.STEER_DEADZONE)
	filter.smoothing = Settings.get_float(SettingKeys.STEER_SMOOTHING)
	filter.exponent = _STEER_EXPONENT / Settings.get_float(SettingKeys.STEER_SENSITIVITY)


## [param press_rate] ist der Pedalweg je Sekunde beim Halten einer Taste.
static func apply_pedal(filter: AxisFilter, press_rate: float) -> void:
	filter.press_rate = press_rate * Settings.get_float(SettingKeys.KEY_PEDAL_SPEED)
	filter.release_rate = _PEDAL_RETURN_RATE
	filter.deadzone = Settings.get_float(SettingKeys.PEDAL_DEADZONE)
	filter.smoothing = Settings.get_float(SettingKeys.PEDAL_SMOOTHING)
	filter.exponent = _PEDAL_EXPONENT / Settings.get_float(SettingKeys.PEDAL_SENSITIVITY)


static func apply_look(filter: AxisFilter) -> void:
	var tempo: float = Settings.get_float(SettingKeys.LOOK_SPEED)
	filter.press_rate = _LOOK_RATE * tempo
	filter.release_rate = _LOOK_RATE * tempo
	filter.counter_rate = _LOOK_RATE * tempo
	filter.deadzone = Settings.get_float(SettingKeys.LOOK_DEADZONE)
	filter.smoothing = _LOOK_SMOOTHING / tempo
	filter.exponent = _LOOK_EXPONENT


## Ausschlag zwischen zwei stufenlosen Aktionen, getrennt nach Tasten (x) und Achsen (y).
static func read(negative: StringName, positive: StringName) -> Vector2:
	return read_one(positive) - read_one(negative)


static func read_one(action: StringName) -> Vector2:
	return Vector2(
		Input.get_action_raw_strength(InputActions.digital_of(action)),
		Input.get_action_raw_strength(InputActions.axis_of(action))
	)
