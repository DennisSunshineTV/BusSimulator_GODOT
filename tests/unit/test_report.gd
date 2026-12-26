extends TestCase
## Prüft Bewertung und Auswertung einer Fahrt.

var _network: LineNetwork = LineNetwork.shared()


func _trip(departure: int = 600) -> Trip:
	return Trip.create(_network.directions("350")[0], departure)


func _driven(delay: float, along: float, gap: float) -> TripReport:
	var trip: Trip = _trip()
	var report: TripReport = TripReport.create(trip)
	report.distance_km = trip.route.length() / 1000.0
	for record: TripReport.StopRecord in report.records:
		record.actual = record.planned + delay
		record.along = along
		record.gap = gap
	return report


func test_report_rewards_a_good_drive() -> void:
	var good: TripReport = _driven(1.0, 0.3, 0.25)
	check(good.stars() == 5, "Gute Fahrt: %.0f Punkte" % good.total())
	check_equal(good.grade(), "Ausgezeichnet", "Note")
	var early: TripReport = _driven(-2.0, 0.3, 0.25)
	check(early.score(TripReport.Part.PUNCTUALITY) < 40.0, "Zu früh abgefahren")
	var late: TripReport = _driven(8.0, 0.3, 0.25)
	check(late.score(TripReport.Part.PUNCTUALITY) < 30.0, "Viel zu spät")
	var sloppy: TripReport = _driven(1.0, 5.0, 1.4)
	check(sloppy.score(TripReport.Part.STOPPING) < 25.0, "Schlecht gehalten")
	# Es zählt, wie oft das je Kilometer vorkommt.
	good.events = {
		RideMonitor.Kind.HARD_BRAKE: roundi(good.distance_km * 0.7),
		RideMonitor.Kind.FAST_CORNER: roundi(good.distance_km * 0.5),
	}
	check(good.score(TripReport.Part.COMFORT) < 60.0, "Unruhige Fahrt")
	good.records[3].was_missed = true
	good.records[3].along = NAN
	check(good.score(TripReport.Part.STOPPING) < 95.0, "Ausgelassener Halt zählt")


func test_stars_fall_with_the_points() -> void:
	var last: int = 5
	var report: TripReport = _driven(1.0, 0.3, 0.25)
	for faults: int in 12:
		report.events = {
			RideMonitor.Kind.HARD_BRAKE: faults * 2, RideMonitor.Kind.SPEEDING: faults * 2,
		}
		for record: TripReport.StopRecord in report.records:
			record.actual = record.planned + 1.0 + faults
		check(report.stars() <= last, "%.0f Punkte, %d Sterne" % [report.total(), report.stars()])
		last = report.stars()
	check(last <= 2, "Eine schlechte Fahrt bekommt %d Sterne" % last)


func test_remark_names_what_went_wrong() -> void:
	var report: TripReport = _driven(1.0, 0.3, 0.25)
	check("ohne Beanstandung" in ReportScreen.remark_on(report), "Lob für eine ruhige Fahrt")
	report.events = {RideMonitor.Kind.HARD_BRAKE: 2}
	report.records[1].was_missed = true
	var remark: String = ReportScreen.remark_on(report)
	check("2× stark gebremst" in remark, remark)
	check("1× an Fahrgästen vorbeigefahren" in remark, remark)


func test_return_trip_follows_after_turning() -> void:
	var trip: Trip = _trip()
	var arrival: float = trip.planned(trip.route.stops.size() - 1)
	var back: Trip = ReportScreen.return_trip(trip, arrival)
	check_equal(back.route, _network.reverse_of(trip.route), "Gegenrichtung")
	check(back.departure > arrival and back.departure < arrival + 90.0, "Bald nach der Ankunft")
	var morning: Trip = ReportScreen.return_trip(trip, 1435.0)
	check_equal(morning.departure, back.route.departures[0], "Nach Betriebsschluss die erste am Morgen")


func test_screen_shows_grade_and_stops() -> void:
	var screen: ReportScreen = ReportScreen.new()
	add_child(screen)
	var report: TripReport = _driven(1.0, 0.3, 0.25)
	report.records[2].along = NAN
	report.records[3].was_missed = true
	screen.open(report)
	await get_tree().process_frame
	var texts: PackedStringArray = []
	for node: Node in screen.find_children("*", "Label", true, false):
		texts.append((node as Label).text)
	check(report.grade() in texts, "Note steht oben")
	check(report.trip.route.destination in texts, "Ziel steht oben")
	var tables: Array[Node] = screen.find_children("*", "Control", true, false).filter(
		func(node: Node) -> bool: return node is ReportTable
	)
	check_equal(tables.size(), 1, "Eine Tabelle")
	var table: ReportTable = tables[0] as ReportTable
	check(table.custom_minimum_size.y > report.records.size() * 30.0, "Platz für jeden Halt")
	screen.queue_free()
