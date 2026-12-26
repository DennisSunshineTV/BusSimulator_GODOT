extends PlayCase
## Eine Linienfahrt von der Auswahl im Hauptmenü bis zur Auswertung und den Fahrten danach.

const _LINE: String = "302"


func test_line_trip_from_menu_to_report() -> void:
	var is_kept: bool = ResourceLoader.has_cached(WorldData.PATH)
	var menu: MainMenu = await open_main_menu()
	if menu == null:
		return
	press_button(menu, "Linienfahrt")
	_choose_line(menu)
	_choose_departure(menu)
	var drive: BusDrive = await start_drive(menu)
	if drive == null or drive.duty == null:
		check(false, "Liniendienst läuft")
		return
	var trip: Trip = drive.duty.trip
	check_equal(trip.route, GameSession.route(), "Gewählte Linie und Richtung")
	check_equal(trip.departure, GameSession.departure, "Gewählte Abfahrt")
	await _check_devices(drive)
	await _restart(drive)
	await _finish(drive)
	await _return(drive)
	await _finish(drive)
	await _drive_on(drive)
	var traces: Dictionary[String, WeakRef] = _trace(drive.get_parent() as GameWorld)
	press_button(drive.pause_menu, "Hauptmenü")
	await arrive_in_menu()
	check_equal(GameSession.mode, GameSession.Mode.LINE, "Das Menü zeigt wieder die Linienfahrt")
	# Bliebe von der Welt etwas übrig, wüchse der Speicher mit jeder weiteren Fahrt. Abgebrochene
	# Aufträge rechnen noch zu Ende und halten sie so lange fest.
	await check_eventually(
		func() -> bool: return Jobs.pending_count() == 0, 30.0, "Kein Auftrag der Fahrt läuft mehr"
	)
	for title: String in traces:
		check(traces[title].get_ref() == null, "%s nach der Fahrt freigegeben" % title)
	check_equal(ResourceLoader.has_cached(WorldData.PATH), is_kept, "Weltdaten nach der Fahrt freigegeben")
	GameSession.is_driving = false


## Schwache Verweise auf die Bestände einer Fahrt, an denen alles andere hängt.
static func _trace(world: GameWorld) -> Dictionary[String, WeakRef]:
	return {
		"Verzeichnis": weakref(world.index), "Grundstücke": weakref(world.index.plots),
		"Oberflächen": weakref(world._materials), "Umland": weakref(world._surroundings),
	}


func _open_page(menu: MainMenu, which: MenuColumn.Page) -> MenuPage:
	press(menu.column.cards[which])
	for node: Node in menu.find_children("*", "VBoxContainer", true, false):
		var page: MenuPage = node as MenuPage
		if page != null and page.visible:
			return page
	check(false, "Seite %s offen" % MenuColumn.Page.find_key(which))
	return null


func _choose_line(menu: MainMenu) -> void:
	var page: MenuPage = _open_page(menu, MenuColumn.Page.LINE)
	for node: Node in page.find_children("*", "Button", true, false):
		var tile: TileButton = node as TileButton
		if tile != null and tile.line == _LINE:
			press(tile)
			break
	check_equal(GameSession.line, _LINE, "Linie gewählt")
	check_equal(GameSession.direction, 0, "Erste Richtung vorgewählt")
	press_button(page, "→  " + LineNetwork.shared().directions(_LINE)[1].destination)
	check_equal(GameSession.direction, 1, "Richtung gewechselt")


func _choose_departure(menu: MainMenu) -> void:
	var tiles: Array[Node] = _open_page(menu, MenuColumn.Page.DEPARTURE).find_children("*", "Button", true, false)
	var departures: PackedInt32Array = GameSession.route().departures
	check_equal(tiles.size(), departures.size(), "Jede Abfahrt steht im Aushang")
	var middle: int = floori(departures.size() * 0.5)
	press(tiles[middle] as Button)
	check_equal(GameSession.departure, departures[middle], "Abfahrt gewählt")
	check_near(Atmosphere.hours * 60.0, departures[middle], 0.1, "Das Licht im Hof passt zur Abfahrt")


## Beschilderung, Bordrechner und Fahrgastbildschirm nennen die Fahrt.
func _check_devices(drive: BusDrive) -> void:
	var route: LineRoute = drive.duty.trip.route
	var equipment: BusEquipment = drive.bus.equipment
	check_equal(equipment.line, _LINE, "Linie auf der Anzeige")
	check_equal(equipment.destination, route.destination, "Ziel auf der Anzeige")
	await get_tree().create_timer(0.8).timeout
	check_equal(equipment.route_info.stops[0], route.stops[0].name, "Nächster Halt im Bus")
	check_equal(
		equipment.route_info.stops.size(), mini(RouteInfo.SHOWN, route.stops.size()), "Folgende Halte im Bus"
	)
	check(drive.hud.card.visible and not drive.hud.conditions.visible, "Fahrtkarte in der Fahranzeige")


func _restart(drive: BusDrive) -> void:
	drive.duty.service.next = 1
	var trip: Trip = drive.duty.trip
	await tap(KEY_ESCAPE)
	press_button(drive.pause_menu, "Fahrt neu beginnen")
	check(not get_tree().paused, "Das Spiel läuft weiter")
	check_equal(drive.duty.trip, trip, "Gleiche Fahrt")
	await _check_first_stop(drive)


## Der Bus steht an der ersten Haltestelle und ist zur Abfahrt bereit.
func _check_first_stop(drive: BusDrive) -> void:
	await check_eventually(drive.is_ready_to_drive, 30.0, "Straße und Fahrgäste sind da")
	await get_tree().create_timer(0.4).timeout
	var service: LineService = drive.duty.service
	check_equal(service.next, 0, "Die Fahrt beginnt von vorn")
	check(service.is_standing_at(0), "Der Bus steht an der ersten Haltestelle")
	check(drive.driver.is_enabled and drive.hud.visible, "Der Fahrer hat wieder das Steuer")
	check_near(
		service.trip.departure - LineService.now(), LineDuty.LEAD_MINUTES, 0.3, "Kurz vor der Abfahrt"
	)


func _finish(drive: BusDrive) -> void:
	drive.duty.finished.emit(drive.duty.service.report)
	await check_eventually(func() -> bool: return drive.report_screen.visible, 5.0, "Auswertung erscheint")
	check(not drive.driver.is_enabled and not drive.hud.visible, "Der Bus bleibt währenddessen stehen")


func _return(drive: BusDrive) -> void:
	var before: Trip = drive.duty.trip
	press_button(drive.report_screen, "Rückfahrt")
	check(not drive.report_screen.visible, "Auswertung geschlossen")
	check_equal(drive.duty.trip.route, LineNetwork.shared().reverse_of(before.route), "Gegenrichtung")
	check(drive.duty.trip.departure > before.departure, "Spätere Abfahrt")
	check_equal(drive.bus.equipment.destination, drive.duty.trip.route.destination, "Neues Ziel auf der Anzeige")
	await _check_first_stop(drive)


func _drive_on(drive: BusDrive) -> void:
	press_button(drive.report_screen, "Frei weiterfahren")
	check(drive.duty == null, "Kein Fahrplan mehr")
	check_equal(drive.bus.equipment.destination, "Dienstfahrt", "Beschilderung ohne Linie")
	check(drive.driver.is_enabled and drive.hud.conditions.visible, "Fahranzeige der freien Fahrt")
	await get_tree().process_frame
	check(drive.bus.equipment.route_info == null, "Bordrechner ohne Fahrplan")
	await tap(KEY_ESCAPE)
	check(get_tree().paused, "Pause nach dem Dienst")
	for node: Node in drive.pause_menu.find_children("*", "Button", true, false):
		var button: Button = node
		check(button.text != "Fahrt neu beginnen" or not button.is_visible_in_tree(), "Keine Fahrt mehr zum Wiederholen")
