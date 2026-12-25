extends TestCase
## Fährt eine Linie in der echten Welt mit Fahrgästen von der ersten bis zur letzten Haltestelle.
##
## Ohne Angabe ist es die kurze Linie 331; jede andere fährt der Test mit
## [code]--bus=solo --line=350 --direction=koblenz[/code].

const _DEFAULT: PackedStringArray = ["--bus=solo", "--line=331"]
## Spielraum gegenüber dem Fahrplan, etwa für das Warten auf Fahrgäste.
const _PATIENCE: float = 1.35


func test_a_line_is_served_from_first_to_last_stop() -> void:
	var fixture: WorldFixture = await WorldFixture.shared(get_tree())
	var options: LaunchOptions = LaunchOptions.current()
	GameSession.apply(LaunchOptions.parse(_DEFAULT) if options.line.is_empty() else options)
	GameSession.departure = GameSession.route().next_departure(13 * 60)
	var route: LineRoute = GameSession.route()
	fixture.survey(route.path, INF)
	var drive: BusDrive = await fixture.create_drive(self)
	await check_eventually(drive.is_ready_to_drive, 40.0, "Fahrgäste und Kollision bereit")
	Atmosphere.is_running = true
	var service: LineService = drive.duty.service
	var start: float = LineService.now()
	check_near(service.trip.departure - start, LineDuty.LEAD_MINUTES, 0.2, "Vorlauf bis zur Abfahrt")
	var rough: Array[String] = []
	service.monitor.event.connect(func(kind: RideMonitor.Kind) -> void:
		rough.append("%s bei %.0f m" % [RideMonitor.Kind.find_key(kind), service.progress])
	)
	var pilot: LinePilot = LinePilot.new(service)
	pilot.keeps_schedule = true
	var most_seconds: float = (route.duration() + LineDuty.LEAD_MINUTES) * 60.0 * _PATIENCE
	var seconds: float = 0.0
	while service.phase != LineService.Phase.FINISHED and seconds < most_seconds:
		pilot.drive()
		for _step: int in 12:
			await get_tree().physics_frame
		seconds += 0.1
		if not drive.is_ready_to_drive():
			# Die Fahrt läuft schneller als die Uhr; die Kollision lädt nebenher in echter Zeit.
			OS.delay_msec(40)
	check_equal(
		service.phase, LineService.Phase.FINISHED, "Fahrt beendet nach %.0f s an Halt %d" % [seconds, service.next]
	)
	check_near(LineService.now() - start, seconds / 60.0, 0.3, "Die Uhr läuft in Echtzeit")
	_check_stops(service)
	_check_riders(service)
	check(service.report.total() > 88.0, "Bewertung %.2f" % service.report.total())
	check(rough.size() <= 1, "Ruhige Fahrt: %s" % ", ".join(rough))
	drive.free()
	GameSession.departure = -1
	Atmosphere.is_running = false


func _check_stops(service: LineService) -> void:
	for record: TripReport.StopRecord in service.report.records:
		check(not record.was_missed, "%s nicht verpasst" % record.stop.name)
		if record.was_served():
			check(absf(record.along) < 1.5, "%s: %.1f m neben dem Haltepunkt" % [record.stop.name, record.along])
			check(record.gap > 0.0 and record.gap < 1.2, "%s: %.2f m vom Bord" % [record.stop.name, record.gap])


## Wer mitwollte, ist eingestiegen, und wer unterwegs hinauswollte, ist ausgestiegen.
func _check_riders(service: LineService) -> void:
	const UNFINISHED: Array[Rider.State] = [
		Rider.State.WAITING, Rider.State.LEFT_BEHIND, Rider.State.BOARDING, Rider.State.LEAVING
	]
	var riders: Array[Rider] = service.demand.riders
	var last: int = service.route.stops.size() - 1
	var forgotten: Array[Rider] = riders.filter(func(rider: Rider) -> bool:
		return rider.state in UNFINISHED or rider.to <= last and rider.state != Rider.State.GONE
	)
	var fates: Array = forgotten.map(func(rider: Rider) -> String:
		return "%d nach %d %s" % [rider.from, rider.to, Rider.State.find_key(rider.state)]
	)
	check(forgotten.is_empty(), "Alle %d Fahrgäste ans Ziel gebracht: %s" % [riders.size(), ", ".join(fates)])
	var boarded: int = 0
	var alighted: int = 0
	for record: TripReport.StopRecord in service.report.records:
		boarded += record.boarded
		alighted += record.alighted
	var aboard: int = riders.filter(func(rider: Rider) -> bool: return rider.from == Rider.ABOARD).size()
	var beyond: int = riders.filter(func(rider: Rider) -> bool: return rider.to > last).size()
	check_equal(boarded, riders.size() - aboard, "Eingestiegene gezählt")
	check_equal(alighted, riders.size() - beyond, "Ausgestiegene gezählt")
