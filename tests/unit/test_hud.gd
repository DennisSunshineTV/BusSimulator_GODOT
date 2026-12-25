extends TestCase
## Prüft Hinweise, Texte und Bildschirme rund um die Fahrt.


func test_hints_lead_to_departure() -> void:
	var bus: Bus = Bus.create(BusSpec.Id.SOLO)
	bus.controls.parking_brake = true
	bus.powertrain.selector = Powertrain.Selector.NEUTRAL
	check_equal(_next_action(bus), InputActions.GEAR_DRIVE, "Zuerst die Fahrstufe")
	bus.powertrain.selector = Powertrain.Selector.DRIVE
	check_equal(_next_action(bus), InputActions.PARKING_BRAKE, "Dann die Feststellbremse")
	bus.controls.parking_brake = false
	bus.controls.stop_brake = true
	check_equal(_next_action(bus), InputActions.STOP_BRAKE, "Dann die Haltestellenbremse")
	bus.controls.stop_brake = false
	check_equal(_next_action(bus), InputActions.THROTTLE, "Dann das Gas")
	bus.equipment.set_door(0, true, 0.0)
	check_equal(_next_action(bus), InputActions.ALL_DOORS, "Offene Türen gehen vor")
	bus.speed = 5.0
	check(HintBar.next_step(bus, null) == null, "Während der Fahrt kein Hinweis")
	bus.free()


func _next_action(bus: Bus) -> StringName:
	var step: HintBar.Step = HintBar.next_step(bus, null)
	return step.actions[0] if step != null else &""


func test_help_names_every_driving_action() -> void:
	var shown: Array[StringName] = []
	for entry: Array in HelpPanel.entries():
		var actions: Array[StringName] = []
		actions.assign(entry[1] as Array)
		for action: StringName in actions:
			check(InputActions.find(action) != null, "Aktion %s gibt es" % action)
			check(not KeyLabel.of(action).is_empty(), "%s hat eine Taste" % action)
			shown.append(action)
	for action: InputAction in InputActions.all():
		if action.group in [InputAction.Group.DRIVING, InputAction.Group.EQUIPMENT]:
			check(action.id in shown or action.id in InputActions.DOORS, "%s steht in der Hilfe" % action.label)


func test_distances_and_delays_read_well() -> void:
	check_equal(TripCard.distance_text(-2.0), "am Halt", "Am Halt")
	check_equal(TripCard.distance_text(47.4), "47 m", "Kurz davor")
	check_equal(TripCard.distance_text(243.0), "240 m", "Auf Zehner gerundet")
	check_equal(TripCard.distance_text(1240.0), "1,2 km", "Kilometer")
	check_equal(Timetable.delay_text(0.3), "pünktlich", "Pünktlich")
	check_equal(Timetable.delay_text(3.2), "+3 min", "Zu spät")
	check_equal(Timetable.delay_text(-2.1), "−2 min", "Zu früh")
	check_equal(UiStyle.delay_color(0.3), UiStyle.GOOD, "Pünktlich ist grün")
	check_equal(UiStyle.delay_color(9.0), UiStyle.BAD, "Viel zu spät ist rot")


func test_stop_list_follows_the_trip() -> void:
	var trip: Trip = Trip.create(LineNetwork.shared().routes[0], 600)
	var rows: Array[StopList.Row] = StopList.rows_of(trip, 2)
	check_equal(rows.size(), trip.route.stops.size(), "Eine Zeile je Halt")
	check_equal(rows[1].state, StopList.State.PASSED, "Vorbei")
	check_equal(rows[2].state, StopList.State.HERE, "Aktueller Halt")
	check_equal(rows[3].state, StopList.State.AHEAD, "Kommt noch")
	check_equal(rows[0].time, "10:00", "Abfahrtszeit")
	var list: StopList = StopList.new()
	add_child(list)
	list.show_rows(rows)
	check_near(list.custom_minimum_size.y, rows.size() * StopList.ROW_HEIGHT, 0.1, "Höhe der Liste")
	await get_tree().process_frame
	list.queue_free()


## Bordrechner und Fahrgastbildschirm in allen Zuständen einer Fahrt zeichnen.
func test_screens_show_the_trip() -> void:
	var bus: Bus = Bus.create(BusSpec.Id.ARTICULATED)
	var panel: InstrumentPanel = InstrumentPanel.new()
	panel.bus = bus
	add_child(panel)
	var screen: PassengerScreen = PassengerScreen.new()
	add_child(screen)
	await get_tree().process_frame
	bus.equipment.show_route("350", "Koblenz Hauptbahnhof")
	check(screen.show_state(bus.equipment), "Neues Ziel ändert das Bild")
	check(not screen.show_state(bus.equipment), "Ohne Änderung bleibt es stehen")
	var info: RouteInfo = RouteInfo.new()
	bus.equipment.route_info = info
	for count: int in [4, 2, 1, 0] as Array[int]:
		info.stops = ["Plaidter Straße", "Raiffeisenplatz", "Schillerstraße", "Flöcksmühle"].slice(4 - count)
		info.times = ["10:00", "10:02", "10:03", "10:06"].slice(4 - count)
		check(screen.show_state(bus.equipment), "%d Halte" % count)
		panel.queue_redraw()
		await get_tree().process_frame
	info.stops = ["Plaidter Straße"]
	info.times = ["10:00"]
	screen.show_state(bus.equipment)
	bus.equipment.request_stop()
	check(screen.show_state(bus.equipment), "Haltewunsch erscheint")
	panel.queue_redraw()
	await get_tree().process_frame
	panel.queue_free()
	screen.queue_free()
	bus.free()
