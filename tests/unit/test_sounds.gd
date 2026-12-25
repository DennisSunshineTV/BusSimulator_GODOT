extends TestCase
## Klangbau, Mischpult, Glocken, Vogelstimmen und Ansagetexte.

## Kurze Knackse und Klicks dürfen im Mittel leise sein.
const _LEAST_PEAK: float = 0.08


func _loudest(data: PackedByteArray) -> float:
	var result: int = 0
	for at: int in range(0, data.size(), 2):
		result = maxi(result, absi(data.decode_s16(at)))
	return result / 32768.0


func test_every_sound_is_audible_and_not_clipped() -> void:
	var ids: Array[StringName] = SoundLibrary.all()
	var streams: Array[AudioStreamWAV] = []
	streams.resize(ids.size())
	var peaks: PackedFloat32Array = []
	peaks.resize(ids.size())
	var task: int = WorkerThreadPool.add_group_task(func(number: int) -> void:
		var stream: AudioStreamWAV = SoundLibrary.forge(ids[number])
		streams[number] = stream
		peaks[number] = _loudest(stream.data), ids.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	for number: int in ids.size():
		check(streams[number].get_length() > 0.01, "%s hat eine Länge" % ids[number])
		check(peaks[number] > _LEAST_PEAK, "%s ist hörbar: %.3f" % [ids[number], peaks[number]])
		check(peaks[number] < 0.999, "%s übersteuert nicht: %.3f" % [ids[number], peaks[number]])


func test_loops_join_without_a_click() -> void:
	for id: StringName in [
		SoundLibrary.ROAD_DRY, SoundLibrary.HORN, SoundLibrary.MOTOR,
		SoundLibrary.diesel(EngineSynth.Size.CITY, 0, true),
	] as Array[StringName]:
		var stream: AudioStreamWAV = SoundLibrary.stream(id)
		check_equal(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s läuft als Schleife" % id)
		var data: PackedByteArray = stream.data
		var frame: int = 4 if stream.stereo else 2
		var largest: int = 0
		for at: int in range(frame, data.size(), frame):
			largest = maxi(largest, absi(data.decode_s16(at) - data.decode_s16(at - frame)))
		var seam: int = absi(data.decode_s16(0) - data.decode_s16(data.size() - frame))
		check(seam <= largest, "%s: Sprung %d an der Naht, sonst höchstens %d" % [id, seam, largest])


func test_requested_sounds_arrive_once() -> void:
	var wanted: Array[StringName] = [SoundLibrary.SWITCH, SoundLibrary.PRESS]
	SoundLibrary.request(wanted)
	SoundLibrary.request(wanted)
	await SoundLibrary.build(wanted, get_tree())
	check(SoundLibrary.has_all(wanted), "Klänge vorhanden")
	check_equal(SoundLibrary.stream(wanted[0]), SoundLibrary.stream(wanted[0]), "Derselbe Klang bleibt erhalten")


func test_every_bus_knows_its_sounds() -> void:
	var known: Array[StringName] = SoundLibrary.all()
	for id: BusSpec.Id in BusSpec.Id.values() as Array[BusSpec.Id]:
		var spec: BusSpec = BusSpec.create(id)
		var needed: Array[StringName] = BusSounds.needed(spec)
		check(needed.all(known.has), "%s: alle Klänge haben ein Rezept" % spec.title())
		var is_electric: bool = spec.drive == BusSpec.Drive.ELECTRIC
		check_equal(SoundLibrary.INVERTER in needed, is_electric, "%s: Umrichter" % spec.title())


func _db(channel: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(channel))


func test_walls_muffle_what_is_on_the_other_side() -> void:
	SoundMixer.setup()
	SoundMixer.set_world_level(1.0)
	SoundMixer.set_listener(0.0, 0.0)
	var nature_outside: float = _db(SoundMixer.NATURE_OUTSIDE)
	var cabin_outside: float = _db(SoundMixer.VEHICLE_INSIDE)
	SoundMixer.set_listener(1.0, 0.0)
	var nature_inside: float = _db(SoundMixer.NATURE_OUTSIDE)
	check(nature_inside < nature_outside - 6.0, "Im Bus ist die Landschaft leiser")
	check(_db(SoundMixer.VEHICLE_INSIDE) > cabin_outside + 6.0, "Im Bus ist der Innenraum lauter")
	SoundMixer.set_listener(1.0, 1.0)
	check(_db(SoundMixer.NATURE_OUTSIDE) > nature_inside + 3.0, "Offene Türen lassen die Landschaft herein")
	SoundMixer.set_listener(0.0, 0.0)
	SoundMixer.set_world_level(0.0)


func test_volume_settings_reach_the_mixer() -> void:
	SoundMixer.setup()
	var before: float = _db(&"Master")
	Settings.change(SettingKeys.VOLUME, 0.4)
	check_near(_db(&"Master"), linear_to_db(0.16), 0.1, "Gesamtlautstärke")
	Settings.change(SettingKeys.VOLUME, 0.0)
	check(_db(&"Master") <= -79.0, "Bei null ist das Spiel stumm")
	Settings.reset(SettingKeys.SOUND)
	check_near(_db(&"Master"), before, 0.1, "Zurückgesetzt")


func _count(strokes: Array[BellRinger.Stroke], bell: int) -> int:
	return strokes.filter(func(stroke: BellRinger.Stroke) -> bool: return stroke.bell == bell).size()


func test_church_clock_strikes_quarters_and_hours() -> void:
	check_equal(BellRinger.strokes_at(9 * 4 + 1).size(), 2, "Viertel nach neun: ein Doppelschlag")
	check_equal(BellRinger.strokes_at(9 * 4 + 3).size(), 6, "Viertel vor zehn: drei Doppelschläge")
	check_equal(_count(BellRinger.strokes_at(9 * 4), 0), 9, "Neun Stundenschläge")
	check_equal(_count(BellRinger.strokes_at(15 * 4), 0), 3, "Drei Uhr nachmittags")
	check(BellRinger.strokes_at(12 * 4).size() > 60, "Um zwölf wird geläutet")
	check(BellRinger.strokes_at(3 * 4).is_empty(), "Nachts schweigt die Uhr")


func test_church_clock_follows_the_time() -> void:
	var ringer: BellRinger = BellRinger.new()
	check_equal(ringer.update(8.2, 0.1), -1, "Beim Start schlägt nichts")
	var strokes: int = 0
	for _step: int in 200:
		strokes += 1 if ringer.update(8.26, 0.1) >= 0 else 0
	check_equal(strokes, 2, "Viertel nach acht")
	check_equal(ringer.update(14.0, 0.1), -1, "Nach einem Zeitsprung schlägt nichts")


func test_birds_keep_season_and_time_of_day() -> void:
	var spring: float = Birdsong.eagerness(Birdsong.Species.BLACKBIRD, 125, 0.2, 0.5, 0.5)
	check(spring > 0.2, "Amsel in der Dämmerung im Mai: %.2f" % spring)
	check_near(Birdsong.eagerness(Birdsong.Species.BLACKBIRD, 20, 0.2, 0.5, 0.5), 0.0, 0.01, "Im Januar singt keine Amsel")
	check_near(Birdsong.eagerness(Birdsong.Species.SPARROW, 125, 0.0, 0.5, 1.0), 0.0, 0.01, "Nachts schlafen Spatzen")
	check(Birdsong.eagerness(Birdsong.Species.OWL, 125, 0.0, 1.0, 0.0) > 0.2, "Nachts ruft die Eule im Wald")


func test_announcements_name_line_and_stops() -> void:
	var route: LineRoute = LineNetwork.shared().directions("350")[0]
	check(Announcer.welcome(route).contains(route.destination), "Ziel genannt")
	check(Announcer.welcome(route).begins_with("Linie 350"), "Linie genannt")
	var last: int = route.stops.size() - 1
	for index: int in range(1, last + 1):
		var text: String = Announcer.next_stop(route, index)
		check(text.begins_with("Nächster Halt: ") and text.contains(route.stops[index].name), text)
		check_equal(text.contains("endet"), index == last, "Nur am letzten Halt endet der Bus")


func test_german_voice_is_preferred() -> void:
	var voices: Array[Dictionary] = [
		{"id": "a", "name": "Microsoft Zira", "language": "en_US"},
		{"id": "b", "name": "Microsoft Stefan", "language": "de_DE"},
		{"id": "c", "name": "Microsoft Katja", "language": "de_DE"},
	]
	check_equal(Speech.choose(voices), "c", "Bevorzugte Stimme")
	check_equal(Speech.choose(voices.slice(0, 2)), "b", "Andere deutsche Stimme")
	check_equal(Speech.choose(voices.slice(0, 1)), "", "Ohne deutsche Stimme bleibt es beim Gong")
