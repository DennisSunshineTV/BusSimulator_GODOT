extends TestCase
## Prüft Belegungen, Kennlinien und die Übersetzung von Gamepad und Tastatur in Fahrwünsche.

const _STEP: float = 1.0 / 120.0


func _exit_tree() -> void:
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT] as Array[JoyAxis]:
		_move_axis(axis, 0.0)
	Bindings.reset()
	Settings.reset(SettingKeys.STEERING + SettingKeys.PEDALS + SettingKeys.LOOK)


func _move_axis(axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _send_key(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_binding_text_round_trip() -> void:
	for text: String in ["key:87", "mouse:8", "pad:0", "axis:5+", "axis:0-"] as Array[String]:
		var binding: InputBinding = InputBinding.parse(text)
		check(binding != null, "%s lesbar" % text)
		if binding == null:
			continue
		check_equal(binding.to_text(), text, "Textform")
		check(binding.equals(InputBinding.from_event(binding.to_event())), "%s als Ereignis" % text)
	for text: String in ["", "key:", "key:abc", "axis:5", "pad:999", "mouse:1", "maus:2"] as Array[String]:
		check(InputBinding.parse(text) == null, "„%s“ abgelehnt" % text)


func test_defaults_are_unique_and_complete() -> void:
	var used: Dictionary[String, String] = {}
	for action: InputAction in InputActions.all():
		if not action.is_configurable():
			continue
		check(not action.label.is_empty(), "%s hat einen Namen" % action.id)
		check(action.defaults[InputAction.Slot.KEY] != null, "%s per Tastatur erreichbar" % action.label)
		for slot: int in action.defaults.size():
			var binding: InputBinding = action.defaults[slot]
			if binding == null:
				continue
			check(InputAction.accepts(slot as InputAction.Slot, binding), "%s: Platz passt" % action.label)
			var text: String = binding.to_text()
			check(not used.has(text), "%s doppelt: %s und %s" % [text, action.label, used.get(text, "")])
			used[text] = action.label


func test_damaged_bindings_fall_back() -> void:
	var action: InputAction = InputActions.find(InputActions.BRAKE)
	check_equal(InputAction.encode(action.decode("Unsinn")), InputAction.encode(action.defaults), "Standard")
	check_equal(InputAction.encode(action.decode("key:90||pad:x")), "key:90||axis:4+", "Nur Defektes ersetzt")
	check_equal(InputAction.encode(action.decode("pad:1||key:65")), "key:83||axis:4+", "Falsches Gerät ersetzt")
	var pause: InputAction = InputActions.find(InputActions.PAUSE)
	check(pause.decode("||")[InputAction.Slot.KEY] != null, "Esc bleibt immer Pause")


func test_assigning_moves_a_binding() -> void:
	var robbed: StringName = Bindings.assign(
		InputActions.HAZARD, InputAction.Slot.KEY, InputBinding.key(KEY_Q)
	)
	check_equal(robbed, InputActions.INDICATOR_LEFT, "Bisherige Aktion gemeldet")
	check(Bindings.of(InputActions.INDICATOR_LEFT)[InputAction.Slot.KEY] == null, "Dort entfernt")
	_send_key(KEY_Q, true)
	check(Input.is_action_pressed(InputActions.HAZARD), "Neue Taste wirkt")
	check(not Input.is_action_pressed(InputActions.INDICATOR_LEFT), "Alte Aktion bleibt aus")
	_send_key(KEY_Q, false)
	_send_key(KEY_H, true)
	check(not Input.is_action_pressed(InputActions.HAZARD), "Alte Taste wirkt nicht mehr")
	_send_key(KEY_H, false)
	robbed = Bindings.assign(InputActions.HELP, InputAction.Slot.KEY, InputBinding.key(KEY_ESCAPE))
	check_equal(robbed, InputActions.PAUSE, "Esc ist vergeben")
	check(not Bindings.of(InputActions.HELP)[InputAction.Slot.KEY].equals(InputBinding.key(KEY_ESCAPE)), "Esc bleibt frei")
	Bindings.reset()
	check_equal(KeyLabel.of(InputActions.HAZARD), "H", "Zurückgesetzt")


func test_response_curve() -> void:
	var filter: AxisFilter = AxisFilter.new()
	filter.deadzone = 0.1
	filter.exponent = 1.6
	check_equal(filter.shape(0.09), 0.0, "Totzone")
	check(filter.shape(0.12) > 0.0 and filter.shape(0.12) < 0.02, "Weicher Beginn ohne Sprung")
	check_near(filter.shape(1.0), 1.0, 0.0001, "Voller Ausschlag")
	check_near(filter.shape(-0.98), -1.0, 0.0001, "Voll auch bei nicht ganz erreichtem Rand")
	var last: float = 0.0
	for step: int in 101:
		var result: float = filter.shape(step / 100.0)
		check(result >= last, "Kennlinie steigt")
		last = result
	var fine: float = filter.shape(0.4)
	Settings.change(SettingKeys.STEER_SENSITIVITY, 1.5)
	ControlTuning.apply_steering(filter)
	check(filter.shape(0.4) > fine, "Empfindlichkeit hebt die Mitte an")


func test_smoothing_does_not_depend_on_frame_rate() -> void:
	var fast: AxisFilter = AxisFilter.new()
	var slow: AxisFilter = AxisFilter.new()
	fast.smoothing = 0.1
	slow.smoothing = 0.1
	for _step: int in 24:
		fast.update(0.0, 1.0, 1.0 / 240.0)
	for _step: int in 3:
		slow.update(0.0, 1.0, 1.0 / 30.0)
	check_near(fast.value(), slow.value(), 0.001, "Gleicher Verlauf")
	check(fast.value() > 0.5 and fast.value() < 0.75, "Weicher Übergang (%.2f)" % fast.value())


func test_driver_follows_gamepad_and_keys() -> void:
	var driver: BusDriver = BusDriver.new()
	driver.bus = Bus.create(BusSpec.Id.SOLO)
	add_child(driver)
	driver.set_physics_process(false)
	var controls: BusControls = driver.bus.controls
	_move_axis(JOY_AXIS_LEFT_X, 0.05)
	_run(driver, 0.5)
	check_equal(controls.steering, 0.0, "Kleiner Stickfehler lenkt nicht")
	_move_axis(JOY_AXIS_LEFT_X, -0.5)
	_run(driver, 1.0)
	check(controls.steering < -0.15 and controls.steering > -0.5, "Halber Ausschlag lenkt fein (%.2f)" % controls.steering)
	_move_axis(JOY_AXIS_LEFT_X, 0.0)
	_move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.5)
	_run(driver, 1.0)
	check(controls.throttle > 0.2 and controls.throttle < 0.6, "Halbes Gas (%.2f)" % controls.throttle)
	check_near(controls.steering, 0.0, 0.001, "Lenkung mittig")
	_move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_run(driver, 1.0)
	check_near(controls.throttle, 0.0, 0.001, "Gas weg")
	_send_key(KEY_A, true)
	_run(driver, 0.1)
	check(controls.steering < -0.1 and controls.steering > -0.6, "Taste lenkt allmählich (%.2f)" % controls.steering)
	_run(driver, 1.0)
	check_equal(controls.steering, -1.0, "Gehalten: voller Einschlag")
	_send_key(KEY_A, false)
	driver.bus.free()


## Losgelassen schlagen die Räder nicht weiter ein, sondern laufen langsam geradeaus.
func test_wheels_run_back_slowly_after_releasing_the_keys() -> void:
	var driver: BusDriver = BusDriver.new()
	driver.bus = Bus.create(BusSpec.Id.SOLO)
	add_child(driver)
	driver.set_physics_process(false)
	var steering: BusSteering = driver.bus.steering
	var lock: float = steering.limit_at(0.0)
	_send_key(KEY_A, true)
	_run(driver, 0.6)
	_send_key(KEY_A, false)
	var turned: float = -steering.angle
	check(turned > lock * 0.2 and turned < lock * 0.5, "Kurz gedrückt: %.0f°" % rad_to_deg(turned))
	_run(driver, 0.1)
	check(-steering.angle < turned and -steering.angle > turned * 0.8, "Dreht nicht weiter ein, geht langsam zurück")
	_send_key(KEY_A, true)
	_run(driver, 3.0)
	check_near(-steering.angle, lock, 0.001, "Gehalten: voller Einschlag")
	_send_key(KEY_A, false)
	var alone: float = _seconds_until_straight(driver)
	check_near(alone, Settings.get_float(SettingKeys.KEY_STEER_RETURN), 0.1, "Rücklauf wie eingestellt")
	_run(driver, 0.2)
	check_near(steering.angle, 0.0, 0.0001, "Bleibt geradeaus")
	_send_key(KEY_A, true)
	_run(driver, 3.0)
	_send_key(KEY_A, false)
	_send_key(KEY_D, true)
	check(_seconds_until_straight(driver) < alone * 0.6, "Gegenlenken geht schneller")
	_send_key(KEY_D, false)
	check(steering.caster(14.0) > 2.0 * steering.caster(0.0), "In Fahrt stellen sich die Räder schneller gerade")
	driver.bus.free()


## Im Schritttempo lassen sich die Räder aller Busse weiter einschlagen. Ein schon weit geknickter
## Gelenkzug bekommt nichts dazu.
func test_lock_grows_at_walking_pace() -> void:
	for spec: BusSpec in BusSpec.types():
		var steering: BusSteering = BusSteering.new(spec)
		for kmh: float in [0.0, 2.5, 5.0] as Array[float]:
			var extra: float = rad_to_deg(steering.limit_at(kmh / 3.6)) - spec.max_steer_degrees
			check_near(extra, 6.0, 0.01, "%s: Zugabe bei %.0f km/h" % [spec.display_name, kmh])
		check_near(rad_to_deg(steering.limit_at(12.5 / 3.6)), spec.max_steer_degrees, 0.01, "%s: ab 12 km/h wie immer" % spec.display_name)
		steering.fold = deg_to_rad(48.0)
		check_near(rad_to_deg(steering.limit_at(0.0)), spec.max_steer_degrees, 0.01, "%s: geknickt ohne Zugabe" % spec.display_name)


## Über 50 km/h darf stärker eingeschlagen werden, auf Schnee nicht.
func test_lock_grows_on_fast_roads() -> void:
	const FAST: float = 70.0 / 3.6
	const TOWN: float = 45.0 / 3.6
	for spec: BusSpec in BusSpec.types():
		var steering: BusSteering = BusSteering.new(spec)
		var before: float = INF
		for kmh: int in range(0, 101):
			var limit: float = steering.limit_at(kmh / 3.6)
			check(limit <= before, "%s: Einschlag wächst nicht mit dem Tempo (%d km/h)" % [spec.display_name, kmh])
			before = limit
		var dry: Vector2 = Vector2(steering.limit_at(TOWN), steering.limit_at(FAST))
		steering.grip = 0.36
		var snowy: Vector2 = Vector2(steering.limit_at(TOWN), steering.limit_at(FAST))
		check_near(dry.x, snowy.x, 0.0001, "%s: im Ort unverändert" % spec.display_name)
		check_near(dry.y / snowy.y, 1.3, 0.02, "%s: Zugabe auf der Landstraße" % spec.display_name)


func _seconds_until_straight(driver: BusDriver) -> float:
	var elapsed: float = 0.0
	while driver.bus.steering.angle < -0.001 and elapsed < 10.0:
		_run(driver, _STEP)
		elapsed += _STEP
	return elapsed


## Lässt Fahrer und Lenkung laufen, ohne dass der Bus fährt.
func _run(driver: BusDriver, seconds: float) -> void:
	for _step: int in roundi(seconds / _STEP):
		driver._physics_process(_STEP)
		driver.bus.steering.update(driver.bus.controls.steering, driver.bus.speed, _STEP)


func test_axis_as_button_triggers_once() -> void:
	Bindings.assign(
		InputActions.HAZARD, InputAction.Slot.PAD, InputBinding.axis(JOY_AXIS_TRIGGER_LEFT, 1)
	)
	var counts: Array[int] = [0]
	var listener: _Listener = _Listener.new()
	listener.counts = counts
	add_child(listener)
	for value: float in [0.3, 0.6, 0.8, 1.0, 0.7, 0.2, 0.9] as Array[float]:
		_move_axis(JOY_AXIS_TRIGGER_LEFT, value)
		await get_tree().process_frame
	check_equal(counts[0], 2, "Zweimal durchgedrückt")


## Umschalt, Strg und Alt liegen neben den Fahrtasten und werden leicht mitgedrückt.
func test_modifier_keys_do_not_interrupt() -> void:
	for modifier: StringName in [&"shift_pressed", &"ctrl_pressed", &"alt_pressed"] as Array[StringName]:
		for is_down: bool in [true, false] as Array[bool]:
			var event: InputEventKey = InputEventKey.new()
			event.physical_keycode = KEY_W
			event.pressed = is_down
			event.set(modifier, true)
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			check_equal(
				ControlTuning.read_one(InputActions.THROTTLE).x, float(is_down),
				"Gas mit %s, gedrückt: %s" % [modifier, is_down]
			)


func test_a_held_key_lets_go_when_it_is_reassigned() -> void:
	_send_key(KEY_W, true)
	check_equal(ControlTuning.read_one(InputActions.THROTTLE).x, 1.0, "Taste gibt Gas")
	Bindings.assign(InputActions.THROTTLE, InputAction.Slot.KEY, InputBinding.key(KEY_G))
	check_equal(ControlTuning.read_one(InputActions.THROTTLE).x, 0.0, "Umbelegt gibt sie keines mehr")
	_send_key(KEY_W, false)
	Bindings.reset()


func test_an_unplugged_gamepad_lets_go() -> void:
	_move_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await get_tree().process_frame
	check(Bindings.is_gamepad_active, "Gamepad erkannt")
	check_equal(ControlTuning.read_one(InputActions.THROTTLE).y, 1.0, "Auslöser gibt Gas")
	var losses: Array[int] = [0]
	var count: Callable = func() -> void: losses[0] += 1
	Bindings.gamepad_lost.connect(count)
	Input.joy_connection_changed.emit(Bindings.gamepad, false)
	Input.joy_connection_changed.emit(Bindings.gamepad + 1, false)
	Bindings.gamepad_lost.disconnect(count)
	check_equal(losses[0], 1, "Nur das benutzte Gamepad fehlt")
	check_equal(ControlTuning.read_one(InputActions.THROTTLE), Vector2.ZERO, "Pedal losgelassen")
	check(not Bindings.is_gamepad_active, "Anzeige zeigt wieder Tasten")


class _Listener:
	extends Node
	var counts: Array[int]

	func _input(event: InputEvent) -> void:
		if InputActions.is_triggered(event, InputActions.HAZARD):
			counts[0] += 1


func test_labels_match_the_device() -> void:
	check_equal(KeyLabel.pad_type("PS5 Controller"), KeyLabel.Pad.PLAYSTATION, "PlayStation")
	check_equal(KeyLabel.pad_type("Nintendo Switch Pro Controller"), KeyLabel.Pad.NINTENDO, "Nintendo")
	check_equal(KeyLabel.pad_type("Xbox Series Controller"), KeyLabel.Pad.XBOX, "Xbox")
	_send_key(KEY_CTRL, true)
	_send_key(KEY_CTRL, false)
	await get_tree().process_frame
	check_equal(KeyLabel.of(InputActions.PARKING_BRAKE), "Leertaste", "Tastatur")
	_move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	await get_tree().process_frame
	check(Bindings.is_gamepad_active, "Gamepad erkannt")
	check_equal(KeyLabel.of(InputActions.PARKING_BRAKE), "B", "Gamepad")
	check_equal(KeyLabel.of(InputActions.CABIN_LIGHT), "I", "Ohne Knopf bleibt die Taste")
	_send_key(KEY_CTRL, true)
	_send_key(KEY_CTRL, false)
	await get_tree().process_frame
	check(not Bindings.is_gamepad_active, "Zurück zur Tastatur")
