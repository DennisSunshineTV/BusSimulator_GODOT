class_name BusDriver
extends Node
## Übersetzt Eingabeaktionen in Bedienwünsche für den Bus.

const _THROTTLE_RATE: float = 1.6
const _BRAKE_RATE: float = 1.4
const _RELEASE_RATE: float = 4.0

var bus: Bus
var is_enabled: bool = true:
	set(value):
		is_enabled = value
		if not value and bus != null:
			bus.controls.throttle = 0.0
			bus.controls.steering = 0.0


func _physics_process(delta: float) -> void:
	if not is_enabled or bus == null:
		return
	var controls: BusControls = bus.controls
	controls.throttle = _approach(
		controls.throttle, Input.get_action_strength(InputActions.THROTTLE), _THROTTLE_RATE, delta
	)
	controls.brake = _approach(
		controls.brake, Input.get_action_strength(InputActions.BRAKE), _BRAKE_RATE, delta
	)
	controls.steering = Input.get_axis(InputActions.STEER_LEFT, InputActions.STEER_RIGHT)


## Pedale kommen weich und lösen schnell.
static func _approach(value: float, target: float, rate: float, delta: float) -> float:
	return move_toward(value, target, (rate if target > value else _RELEASE_RATE) * delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_enabled or bus == null or not event.is_pressed() or event.is_echo():
		return
	var equipment: BusEquipment = bus.equipment
	var speed: float = bus.speed_kmh()
	if event.is_action_pressed(InputActions.PARKING_BRAKE):
		bus.controls.parking_brake = not bus.controls.parking_brake
	elif event.is_action_pressed(InputActions.STOP_BRAKE):
		bus.controls.stop_brake = not bus.controls.stop_brake
	elif event.is_action_pressed(InputActions.GEAR_DRIVE):
		_select(Powertrain.Selector.DRIVE)
	elif event.is_action_pressed(InputActions.GEAR_NEUTRAL):
		_select(Powertrain.Selector.NEUTRAL)
	elif event.is_action_pressed(InputActions.GEAR_REVERSE):
		_select(Powertrain.Selector.REVERSE)
	elif event.is_action_pressed(InputActions.INDICATOR_LEFT):
		equipment.toggle_indicator(BusEquipment.Indicator.LEFT)
	elif event.is_action_pressed(InputActions.INDICATOR_RIGHT):
		equipment.toggle_indicator(BusEquipment.Indicator.RIGHT)
	elif event.is_action_pressed(InputActions.HAZARD):
		equipment.toggle_indicator(BusEquipment.Indicator.HAZARD)
	elif event.is_action_pressed(InputActions.LOW_BEAM):
		equipment.low_beam = not equipment.low_beam
	elif event.is_action_pressed(InputActions.CABIN_LIGHT):
		equipment.cabin_light = not equipment.cabin_light
	elif event.is_action_pressed(InputActions.KNEEL):
		equipment.toggle_kneeling(speed)
	elif event.is_action_pressed(InputActions.ALL_DOORS):
		equipment.toggle_all_doors(speed)
	else:
		for index: int in InputActions.DOORS.size():
			if event.is_action_pressed(InputActions.DOORS[index]):
				equipment.toggle_door(index, speed)


## Vorwärts und rückwärts lassen sich nur im Stand wechseln.
func _select(selector: Powertrain.Selector) -> void:
	var against: bool = float(selector) * bus.speed < -0.5
	if against:
		bus.equipment.notice.emit("Erst anhalten, dann die Fahrtrichtung wechseln")
		return
	bus.powertrain.selector = selector
