extends TestCase
## Sonnenstand, Wetter, Bodenzustand und ihre Wirkung auf den Bus.

const _SUMMER: int = 180
const _WINTER: int = 31


func test_sun_follows_date_and_place() -> void:
	# Wahrer Mittag liegt in Ochtendung im Sommer gegen 13:34 Uhr.
	var noon: Vector2 = SolarPosition.sun(_SUMMER, 13.56)
	check_near(noon.x, 62.9, 0.5, "Höchststand Ende Juni")
	check_near(noon.y, 180.0, 1.5, "Sonne steht mittags im Süden")
	check_near(SolarPosition.sun(_WINTER, 12.7).x, 22.2, 0.6, "Höchststand Ende Januar")
	# Tatsächliche Auf- und Untergänge für 50,35° N, 7,38° O.
	check_near(SolarPosition.sun(_SUMMER, 5.37).x, -0.8, 1.0, "Sonnenaufgang im Juni")
	check_near(SolarPosition.sun(_SUMMER, 21.72).x, -0.8, 1.0, "Sonnenuntergang im Juni")
	check_near(SolarPosition.sun(_WINTER, 17.3).x, -0.8, 1.2, "Sonnenuntergang im Januar")
	check(SolarPosition.sun(_SUMMER, 9.0).y < 130.0, "Vormittags im Osten")
	for azimuth: float in [90.0, 180.0, 215.0, 270.0] as Array[float]:
		var hours: float = SolarPosition.hours_at_azimuth(_SUMMER, azimuth)
		check_near(SolarPosition.sun(_SUMMER, hours).y, azimuth, 0.1, "Uhrzeit zu Azimut %d" % azimuth)


func test_full_moon_stands_opposite_the_sun() -> void:
	for day: int in Season.DAYS:
		check_near(SolarPosition.moon_phase(day, 0.0), 0.5, 0.12, "Fahrten beginnen nahe Vollmond")
	var full: float = 18.8 + 29.530588 * 0.5
	var day_of_full: int = floori(full)
	var hours: float = (full - day_of_full) * 24.0
	var sun: Vector2 = SolarPosition.sun(day_of_full, hours)
	var moon: Vector2 = SolarPosition.moon(day_of_full, hours)
	var toward_sun: Vector3 = EnvironmentRig.direction_to_sun(sun.x, sun.y)
	var toward_moon: Vector3 = EnvironmentRig.direction_to_sun(moon.x, moon.y)
	check(toward_sun.dot(toward_moon) < -0.999, "Vollmond gegenüber der Sonne")


func test_scattering_colors_the_sky() -> void:
	var high: Vector3 = Vector3(0.0, sin(1.0), cos(1.0))
	var low: Vector3 = Vector3(0.0, sin(0.03), cos(0.03))
	var zenith: Vector3 = Scattering.radiance(Vector3.UP, high, 1.7)
	check(zenith.z > zenith.y and zenith.y > zenith.x, "Zenit ist blau")
	var noon: Vector3 = Scattering.transmittance(200.0, high.y, 1.7)
	var evening: Vector3 = Scattering.transmittance(200.0, low.y, 1.7)
	check(noon.x > 0.8 and noon.z / noon.x > 0.7, "Mittagslicht ist fast weiß")
	check(evening.x < noon.x * 0.6, "Tiefe Sonne ist schwächer")
	check(evening.x > evening.y * 1.3 and evening.y > evening.z * 1.5, "Tiefe Sonne ist rötlich")
	var night: Vector3 = Scattering.ambient(Vector3(0.0, -0.4, 0.9).normalized(), 1.7)
	check(night.length() < zenith.length() * 0.001, "Nachts kein Sonnenlicht")


func test_clouds_match_requested_cover() -> void:
	var field: CloudField = CloudField.shared()
	check(field.shape.get_width() == CloudField.SIZE, "Wolkenrauschen erzeugt")
	var up: Vector3 = Vector3(0.0, 1.0, 0.0)
	var shares: PackedFloat32Array = []
	for cover: float in [0.0, 0.12, 0.5, 1.0] as Array[float]:
		var total: float = 0.0
		for step: int in 200:
			total += field.transmittance(
				Vector2(step * 317.0, step * 731.0), up, cover, 0.6, Vector2.ZERO
			)
		shares.append(total / 200.0)
	check_equal(shares[0], 1.0, "Klarer Himmel lässt alles durch")
	check(shares[1] > 0.75, "Vereinzelte Wolken (%.2f)" % shares[1])
	check(shares[2] < shares[1] and shares[2] > 0.15, "Halb bewölkt (%.2f)" % shares[2])
	check(shares[3] < 0.1, "Bedeckt lässt kaum Sonne durch (%.2f)" % shares[3])


func test_weather_blends_without_jumps() -> void:
	for from: int in Weather.Kind.size():
		for to: int in Weather.Kind.size():
			var a: Weather = Weather.create(from as Weather.Kind)
			var b: Weather = Weather.create(to as Weather.Kind)
			check_near(Weather.mix(a, b, 0.0).visibility, a.visibility, 0.1, "Anfang")
			check_near(Weather.mix(a, b, 1.0).visibility, b.visibility, 0.1, "Ende")
			check_near(Weather.mix(a, b, 1.0).rain, b.rain, 0.0001, "Regen am Ende")
			var last: float = a.extinction()
			for step: int in 21:
				var now: float = Weather.mix(a, b, step / 20.0).extinction()
				check(absf(now - last) <= absf(b.extinction() - a.extinction()) * 0.051 + 1e-6, "Stetige Sicht")
				last = now


func test_ground_soaks_dries_and_freezes() -> void:
	var ground: GroundCondition = GroundCondition.new()
	var rain: Weather = Weather.create(Weather.Kind.DOWNPOUR)
	ground.advance(120.0, rain, 15.0, 0.0)
	var wetness: float = ground.wetness
	check(wetness > 0.2 and wetness < 1.0, "Boden wird allmählich nass")
	check(ground.puddles < wetness, "Pfützen brauchen länger")
	ground.settle(rain, 15.0)
	check_near(ground.wetness, 1.0, 0.001, "Dauerregen durchnässt")
	check(ground.puddles > 0.9, "Dauerregen füllt Pfützen")
	var wet_grip: float = ground.grip()
	ground.advance(4.0 * 3600.0, Weather.create(Weather.Kind.CLEAR), 24.0, 1.0)
	check_equal(ground.wetness, 0.0, "Sonne trocknet die Straße")
	check_equal(ground.grip(), 1.0, "Trocken volle Haftung")
	ground.settle(Weather.create(Weather.Kind.SNOW), -3.0)
	check(ground.snow > 0.9 and ground.road_snow < ground.snow, "Straße weniger verschneit als das Feld")
	check(ground.grip() < wet_grip and wet_grip < 0.8, "Schnee rutschiger als Nässe")
	ground.advance(12.0 * 3600.0, Weather.create(Weather.Kind.CLEAR), 9.0, 1.0)
	check_equal(ground.road_snow, 0.0, "Tauwetter räumt die Straße")
	check(ground.snow < 0.2, "Feldschnee taut")


func test_seasons_change_plants() -> void:
	check(Season.leaf_share(_SUMMER) > 0.99, "Volles Laub im Sommer")
	check_equal(Season.leaf_share(_WINTER), 0.0, "Kahle Bäume im Winter")
	check(Season.autumn_color(Season.DAYS[Season.Id.AUTUMN]) > 0.9, "Herbstlaub")
	for id: int in Season.DAYS.size():
		check_equal(Season.of(Season.DAYS[id]), id as Season.Id, "Stichtag liegt in der Jahreszeit")


func test_service_links_season_and_snow() -> void:
	Settings.change(SettingKeys.SEASON, Season.Id.SUMMER)
	Settings.change(SettingKeys.WEATHER, Weather.Kind.SNOW + 1)
	check_equal(Atmosphere.season(), Season.Id.WINTER, "Schnee holt den Winter")
	check(Atmosphere.ground.snow > 0.9, "Schnee liegt sofort")
	check(Atmosphere.temperature() <= 0.0, "Frost bei Schneefall")
	Settings.change(SettingKeys.SEASON, Season.Id.SUMMER)
	check(Atmosphere.kind != Weather.Kind.SNOW, "Kein Schnee im Sommer")
	check(Atmosphere.is_changeable, "Danach wechselhaft")
	check(Atmosphere.ground.snow < 0.01, "Schnee ist weg")
	Settings.reset([SettingKeys.SEASON, SettingKeys.WEATHER])


func test_clock_and_night() -> void:
	Atmosphere.day = 365
	Atmosphere.hours = 23.99
	Atmosphere.time_speed = 60.0
	Atmosphere.advance(1.0)
	check_equal(Atmosphere.day, 1, "Jahreswechsel")
	check(Atmosphere.hours < 0.02, "Mitternacht")
	check_equal(Atmosphere.clock_text(), "00:00", "Uhranzeige")
	Atmosphere.day = _SUMMER
	Atmosphere.hours = 13.0
	check_equal(Atmosphere.lamp_level(), 0.0, "Mittags sind Laternen aus")
	check(not Atmosphere.needs_headlights(), "Mittags kein Abblendlicht nötig")
	check_equal(Atmosphere.lit_share(), 0.0, "Mittags keine erleuchteten Fenster")
	Atmosphere.hours = 23.5
	check_equal(Atmosphere.lamp_level(), 1.0, "Nachts brennen Laternen")
	check(Atmosphere.needs_headlights() and Atmosphere.is_dark(), "Nachts mit Licht")
	var late: float = Atmosphere.lit_share()
	Atmosphere.hours = 3.0
	check(Atmosphere.lit_share() < late * 0.5, "Tief in der Nacht schläft der Ort")
	Atmosphere.apply_settings()


func test_changeable_weather_moves_on() -> void:
	Atmosphere.set_weather(Weather.Kind.OVERCAST, 0.0)
	Atmosphere.is_changeable = true
	Atmosphere.time_speed = 60.0
	var seen: Dictionary[Weather.Kind, bool] = {}
	for _minute: int in 24 * 60:
		Atmosphere.advance(1.0)
		seen[Atmosphere.kind] = true
	check(seen.size() >= 3, "Wetter wechselt über den Tag (%d Lagen)" % seen.size())
	check(not seen.has(Weather.Kind.SNOW), "Im Sommer kein Schnee")
	Atmosphere.day = Season.DAYS[Season.Id.WINTER]
	for _step: int in 40:
		check(Atmosphere._next_kind() not in [Weather.Kind.RAIN, Weather.Kind.DOWNPOUR], "Im Winter Schnee statt Regen")
	Atmosphere.apply_settings()


func _wipe(wipers: WiperDrive, seconds: float, rate: float) -> int:
	var strokes: int = 0
	for _step: int in roundi(seconds * 60.0):
		var before: float = wipers.direction
		wipers.update(1.0 / 60.0, rate)
		if before > 0.0 and wipers.direction < 0.0:
			strokes += 1
	return strokes


func test_wipers_follow_the_rain() -> void:
	var wipers: WiperDrive = WiperDrive.new()
	check_equal(_wipe(wipers, 10.0, 0.0), 0, "Trocken stehen die Wischer")
	var slow: int = _wipe(wipers, 20.0, 0.45)
	var fast: int = _wipe(wipers, 20.0, 1.0)
	check(slow >= 8 and fast > slow, "Mehr Regen, schnellere Wischer (%d, %d)" % [slow, fast])
	check_equal(wipers.water, 1.0, "Ungewischte Flächen sind nass")
	_wipe(wipers, 3.0, 0.0)
	wipers.mode = WiperDrive.Mode.OFF
	_wipe(wipers, 3.0, 1.0)
	check_equal(wipers.share(), 0.0, "Ausgeschaltet in Ruhelage")
	wipers.mode = WiperDrive.Mode.INTERVAL
	var pauses: int = _wipe(wipers, 20.0, 0.1)
	check(pauses >= 3 and pauses < slow, "Intervall wischt seltener (%d)" % pauses)
	_wipe(wipers, 80.0, 0.0)
	check_equal(wipers.water, 0.0, "Scheiben trocknen")


func test_light_automation_yields_to_driver() -> void:
	var equipment: BusEquipment = BusEquipment.new(BusSpec.create(BusSpec.Id.SOLO))
	equipment.follow_daylight(true, false)
	check(equipment.low_beam and not equipment.cabin_light, "Automatik schaltet Abblendlicht")
	equipment.toggle_low_beam()
	equipment.follow_daylight(true, true)
	check(not equipment.low_beam, "Der Fahrer hat Vorrang")
