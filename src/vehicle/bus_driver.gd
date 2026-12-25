class_name BusDriver
extends Node
## Übersetzt Eingabeaktionen in Bedienwünsche für den Bus.

const _THROTTLE_RATE: float = 1.6
const _BRAKE_RATE: float = 1.4

var bus: Bus
var is_enabled: bool = true:
	set(value):
		is_enabled = value
		if not value and bus != null:
			bus.controls.throttle = 0.0
			bus.controls.steering = 0.0
			bus.controls.horn = false
			for filter: AxisFilter in [_steering, _throttle, _brake] as Array[AxisFilter]:
				filter.reset()

var _steering: AxisFilter = AxisFilter.new()
var _throttle: AxisFilter = AxisFilter.new()
var _brake: AxisFilter = AxisFilter.new()
## Rücklauf losgelassener Lenktasten im Stand.
var _steer_return: float = 1.0


func _ready() -> void:
	Settings.changed.connect(func(_key: StringName, _value: Variant) -> void: _apply_settings())
	_apply_settings()


func _apply_settings() -> void:
	ControlTuning.apply_steering(_steering)
	_steer_return = _steering.release_rate
	ControlTuning.apply_pedal(_throttle, _THROTTLE_RATE)
	ControlTuning.apply_pedal(_brake, _BRAKE_RATE)


func _physics_process(delta: float) -> void:
	if not is_enabled or bus == null:
		return
	var controls: BusControls = bus.controls
	controls.horn = Input.is_action_pressed(InputActions.HORN)
	var throttle: Vector2 = ControlTuning.read_one(InputActions.THROTTLE)
	var brake: Vector2 = ControlTuning.read_one(InputActions.BRAKE)
	var steer: Vector2 = ControlTuning.read(InputActions.STEER_LEFT, InputActions.STEER_RIGHT)
	controls.throttle = _throttle.update(throttle.x, throttle.y, delta)
	controls.brake = _brake.update(brake.x, brake.y, delta)
	_steering.release_rate = _steer_return * bus.steering.caster(bus.speed)
	if is_zero_approx(steer.x):
		# Die Räder laufen von dort zurück, wo sie beim Loslassen stehen, statt erst weiter einzuschlagen.
		_steering.cap_keys(absf(bus.steering.share(bus.speed)))
	controls.steering = _steering.update(steer.x, steer.y, delta)


func _unhandled_input(event: InputEvent) -> void:
	if not is_enabled or bus == null or not event.is_pressed() or event.is_echo():
		return
	var equipment: BusEquipment = bus.equipment
	var speed: float = bus.speed_kmh()
	if InputActions.is_triggered(event, InputActions.PARKING_BRAKE):
		bus.controls.parking_brake = not bus.controls.parking_brake
	elif InputActions.is_triggered(event, InputActions.STOP_BRAKE):
		bus.controls.stop_brake = not bus.controls.stop_brake
	elif InputActions.is_triggered(event, InputActions.GEAR_DRIVE):
		_select(Powertrain.Selector.DRIVE)
	elif InputActions.is_triggered(event, InputActions.GEAR_NEUTRAL):
		_select(Powertrain.Selector.NEUTRAL)
	elif InputActions.is_triggered(event, InputActions.GEAR_REVERSE):
		_select(Powertrain.Selector.REVERSE)
	elif InputActions.is_triggered(event, InputActions.INDICATOR_LEFT):
		equipment.toggle_indicator(BusEquipment.Indicator.LEFT)
	elif InputActions.is_triggered(event, InputActions.INDICATOR_RIGHT):
		equipment.toggle_indicator(BusEquipment.Indicator.RIGHT)
	elif InputActions.is_triggered(event, InputActions.HAZARD):
		equipment.toggle_indicator(BusEquipment.Indicator.HAZARD)
	elif InputActions.is_triggered(event, InputActions.LOW_BEAM):
		equipment.toggle_low_beam()
	elif InputActions.is_triggered(event, InputActions.CABIN_LIGHT):
		equipment.toggle_cabin_light()
	elif InputActions.is_triggered(event, InputActions.WIPERS):
		equipment.cycle_wipers()
	elif InputActions.is_triggered(event, InputActions.KNEEL):
		equipment.toggle_kneeling(speed)
	elif InputActions.is_triggered(event, InputActions.ALL_DOORS):
		equipment.toggle_all_doors(speed)
	else:
		for index: int in InputActions.DOORS.size():
			if InputActions.is_triggered(event, InputActions.DOORS[index]):
				equipment.toggle_door(index, speed)


## Vorwärts und rückwärts lassen sich nur im Stand wechseln.
func _select(selector: Powertrain.Selector) -> void:
	var against: bool = float(selector) * bus.speed < -0.5
	if against:
		bus.equipment.notice.emit("Erst anhalten, dann die Fahrtrichtung wechseln")
		return
	bus.powertrain.selector = selector
