extends PlayCase
## Vom Hauptmenü in die freie Fahrt und zurück, mit Tastatur und Gamepad.


## Belegt in den geöffneten Einstellungen eine Taste um, wie es ein Spieler tut.
func _rebind(menu: SettingsMenu, action: StringName, slot: InputAction.Slot, key: Key) -> void:
	menu.table.capture(action, slot)
	check(menu.table.is_capturing(), "Wartet auf Taste")
	await tap(key)
	check(not menu.table.is_capturing(), "Eingabe übernommen")


## Wetter im Pausenmenü umstellen: Der Wechsel zieht noch in der Pause auf.
func _change_weather() -> void:
	Atmosphere.is_running = true
	Settings.change(SettingKeys.WEATHER, Weather.Kind.DOWNPOUR + 1)
	check_equal(Atmosphere.kind, Weather.Kind.DOWNPOUR, "Neues Wetter gewählt")
	var before: float = Atmosphere.weather.cloud_cover
	var clock: float = Atmosphere.hours
	await get_tree().create_timer(0.6).timeout
	check(Atmosphere.weather.cloud_cover > before, "Himmel zieht sich zu")
	check_equal(Atmosphere.hours, clock, "Die Uhr steht in der Pause")
	Atmosphere.set_weather(Weather.Kind.DOWNPOUR, 0.0)


func test_menu_drive_pause_and_back() -> void:
	var menu: MainMenu = await open_main_menu()
	if menu == null:
		return
	press_button(menu, "Freie Fahrt")
	check_equal(GameSession.mode, GameSession.Mode.FREE, "Freie Fahrt gewählt")
	await _choose_bus(menu)
	var drive: BusDrive = await start_drive(menu)
	if drive == null:
		return
	var bus: Bus = drive.bus
	check_equal(bus.spec.id, BusSpec.Id.ARTICULATED, "Gewählter Bus fährt")
	check(drive.duty == null, "Freie Fahrt ohne Fahrplan")

	await tap(KEY_F)
	await tap(KEY_SPACE)
	check(not bus.controls.parking_brake, "Feststellbremse gelöst")
	await send_key(KEY_W, true)
	await get_tree().create_timer(3.0).timeout
	await send_key(KEY_W, false)
	check(bus.speed > 1.0, "Bus fährt an (%.1f m/s)" % bus.speed)
	await send_key(KEY_S, true)
	await get_tree().create_timer(3.0).timeout
	await send_key(KEY_S, false)
	check(absf(bus.speed) < 0.3, "Bus hält an (%.1f m/s)" % bus.speed)

	var view: BusCamera.View = drive.camera.view
	await tap(KEY_C)
	check(drive.camera.view != view, "Ansicht gewechselt")

	await tap(KEY_ESCAPE)
	check(get_tree().paused and drive.pause_menu.visible, "Pause hält das Spiel an")
	await tap(KEY_ESCAPE)
	check(not get_tree().paused, "Pause beendet")
	await _leave_window(drive)
	await _drive_with_gamepad(drive)
	await _lose_gamepad(drive)
	await _change_binding(drive)

	await tap(KEY_ESCAPE)
	await _change_weather()
	press_button(drive.pause_menu, "Hauptmenü")
	menu = await arrive_in_menu()
	check(not get_tree().paused, "Hauptmenü läuft")
	check_equal(menu.selected_bus(), BusSpec.Id.ARTICULATED, "Auswahl bleibt erhalten")
	GameSession.is_driving = false


## Mit den Pfeiltasten durch alle Busse und Türzahlen und zurück zum Gelenkbus.
func _choose_bus(menu: MainMenu) -> void:
	var card: ChoiceCard = menu.column.cards[MenuColumn.Page.BUS]
	press(card)
	await get_tree().create_timer(0.3).timeout
	for type: BusSpec in BusSpec.types():
		check_equal(menu.selected_bus(), type.id, "%s ausgewählt" % type.title())
		for version: BusSpec in BusSpec.versions_of(type.id).slice(1):
			await tap(KEY_RIGHT)
			check_equal(menu.selected_bus(), version.id, "Rechts wählt %s" % version.title())
			await tap(KEY_RIGHT)
			check_equal(menu.selected_bus(), version.id, "Dahinter geht es nicht weiter")
			await tap(KEY_LEFT)
			check_equal(menu.selected_bus(), type.id, "Links wählt %s" % type.title())
		await tap(KEY_DOWN)
	while menu.selected_bus() != BusSpec.Id.ARTICULATED:
		var before: BusSpec.Id = menu.selected_bus()
		await tap(KEY_UP)
		if menu.selected_bus() == before:
			break
	await tap(KEY_ESCAPE)
	check(get_viewport().gui_get_focus_owner() == card, "Esc schließt die Seite")


## Ein Fensterwechsel hält das Spiel an; die Taste zum Weiterfahren löst sonst nichts aus.
func _leave_window(drive: BusDrive) -> void:
	drive.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not get_tree().paused, "Automatische Läufe fahren auch im Hintergrund")
	LaunchOptions.current().run_tests = false
	drive.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	LaunchOptions.current().run_tests = true
	check(get_tree().paused and drive.pause_menu.visible, "Fensterwechsel hält das Spiel an")
	var is_braked: bool = drive.bus.controls.parking_brake
	await tap(KEY_SPACE)
	check(not get_tree().paused, "Leertaste fährt weiter")
	check_equal(drive.bus.controls.parking_brake, is_braked, "Leertaste im Menü lässt die Bremse in Ruhe")


func _lose_gamepad(drive: BusDrive) -> void:
	await move_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	Input.joy_connection_changed.emit(Bindings.gamepad, false)
	check(get_tree().paused, "Ohne Gamepad wartet das Spiel")
	await tap_pad(JOY_BUTTON_A)
	check(not get_tree().paused, "A fährt weiter")
	check(drive.bus.equipment.are_doors_closed(), "A im Menü öffnet keine Tür")
	await get_tree().create_timer(0.5).timeout
	check_near(drive.bus.controls.throttle, 0.0, 0.01, "Das Pedal klemmt nicht")
	await move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)


func _drive_with_gamepad(drive: BusDrive) -> void:
	var bus: Bus = drive.bus
	await move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	await get_tree().create_timer(2.0).timeout
	check(bus.speed > 0.8, "Auslöser gibt Gas (%.1f m/s)" % bus.speed)
	await move_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await move_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await get_tree().create_timer(2.0).timeout
	await move_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(absf(bus.speed) < 0.3, "Auslöser bremst (%.1f m/s)" % bus.speed)
	await tap_pad(JOY_BUTTON_A)
	check(not bus.equipment.are_doors_closed(), "A öffnet die Türen")
	await tap_pad(JOY_BUTTON_A)
	await tap_pad(JOY_BUTTON_START)
	check(get_tree().paused, "Menüknopf hält das Spiel an")
	await tap_pad(JOY_BUTTON_B)
	check(not get_tree().paused, "B setzt fort")
	check(not bus.controls.parking_brake, "B im Menü zieht nicht die Bremse")


func _change_binding(drive: BusDrive) -> void:
	await tap(KEY_ESCAPE)
	press_button(drive.pause_menu, "Einstellungen")
	var menu: SettingsMenu = drive.pause_menu.settings
	check(menu.visible, "Einstellungen offen")
	menu.show_page(SettingsMenu.Page.KEYS)
	await _rebind(menu, InputActions.LOW_BEAM, InputAction.Slot.KEY, KEY_Z)
	await _rebind(menu, InputActions.LOW_BEAM, InputAction.Slot.KEY, KEY_ESCAPE)
	check(menu.visible, "Esc bricht nur die Abfrage ab")
	menu.show_page(SettingsMenu.Page.DRIVING)
	var deadzone: float = Settings.get_float(SettingKeys.STEER_DEADZONE)
	await move_axis(JOY_AXIS_LEFT_X, 0.9)
	await move_axis(JOY_AXIS_LEFT_X, 0.0)
	check_equal(Settings.get_float(SettingKeys.STEER_DEADZONE), deadzone, "Stick verstellt keinen Regler")
	for page: int in SettingsMenu.Page.size():
		menu.show_page(page as SettingsMenu.Page)
		await get_tree().process_frame
	await tap(KEY_ESCAPE)
	check(not menu.visible and get_tree().paused, "Esc führt zurück ins Pausenmenü")
	await tap(KEY_ESCAPE)
	check(not get_tree().paused, "Weiter geht es")
	await tap(KEY_Z)
	check(drive.bus.equipment.low_beam, "Neue Taste schaltet das Licht")
	await tap(KEY_L)
	check(drive.bus.equipment.low_beam, "Alte Taste ist frei")
	Bindings.reset()
