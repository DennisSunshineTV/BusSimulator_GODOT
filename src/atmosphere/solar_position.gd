class_name SolarPosition
extends RefCounted
## Stand von Sonne und Mond über Ochtendung aus Datum und Uhrzeit.
##
## Uhrzeiten sind deutsche Ortszeit einschließlich Sommerzeit, Winkel in Grad. Der Azimut
## zählt von Norden im Uhrzeigersinn.

const LATITUDE: float = 50.35
const LONGITUDE: float = 7.38
const _SYNODIC_MONTH: float = 29.530588
## Neumond am 18. Januar 2026.
const _NEW_MOON_DAY: float = 18.8
const _SUMMER_TIME_FROM: int = 88
const _SUMMER_TIME_TO: int = 297
const _OBLIQUITY: float = 23.44


static func utc_offset(day: int) -> float:
	return 2.0 if day >= _SUMMER_TIME_FROM and day <= _SUMMER_TIME_TO else 1.0


## Höhe (x) und Azimut (y) der Sonne.
static func sun(day: int, hours: float) -> Vector2:
	return _horizontal(_hour_angle(day, hours), _declination(_sun_longitude(day, hours)))


## Höhe (x) und Azimut (y) des Monds; seine Bahnneigung von 5° bleibt unberücksichtigt.
static func moon(day: int, hours: float) -> Vector2:
	var lead: float = moon_phase(day, hours) * 360.0
	return _horizontal(
		_hour_angle(day, hours) - lead, _declination(_sun_longitude(day, hours) + lead)
	)


## 0 ist Neumond, 0,5 Vollmond.
static func moon_phase(day: int, hours: float) -> float:
	return fposmod((day + hours / 24.0 - _NEW_MOON_DAY) / _SYNODIC_MONTH, 1.0)


## Drehung des Sternhimmels: bildet Weltrichtungen auf feste Sternrichtungen ab.
static func star_frame(day: int, hours: float) -> Basis:
	var sidereal: float = deg_to_rad(_hour_angle(day, hours) + _right_ascension(day, hours))
	var pole: Vector3 = Vector3(0.0, sin(deg_to_rad(LATITUDE)), -cos(deg_to_rad(LATITUDE)))
	return Basis(pole, sidereal)


## Uhrzeit, zu der die Sonne im angegebenen Azimut steht.
static func hours_at_azimuth(day: int, azimuth: float) -> float:
	var from: float = 0.0
	var to: float = 24.0
	# Der Azimut wächst von Mitternacht zu Mitternacht stetig; die Tagesgrenze liegt bei
	# wahrer Mitternacht, nicht bei null Uhr.
	var shift: float = -_hour_angle(day, 12.0) / 15.0
	for _step: int in 40:
		var middle: float = (from + to) * 0.5
		if sun(day, middle + shift).y < azimuth:
			from = middle
		else:
			to = middle
	return fposmod(from + shift, 24.0)


static func _sun_longitude(day: int, hours: float) -> float:
	var days: float = day + hours / 24.0
	var anomaly: float = deg_to_rad(360.0 / 365.25 * (days - 3.0))
	return 360.0 / 365.25 * (days - 80.0) + 1.915 * sin(anomaly) + 0.02 * sin(2.0 * anomaly) - 1.9


static func _declination(longitude: float) -> float:
	return rad_to_deg(asin(sin(deg_to_rad(_OBLIQUITY)) * sin(deg_to_rad(longitude))))


static func _right_ascension(day: int, hours: float) -> float:
	var longitude: float = deg_to_rad(_sun_longitude(day, hours))
	return rad_to_deg(atan2(cos(deg_to_rad(_OBLIQUITY)) * sin(longitude), cos(longitude)))


## Zeitgleichung in Minuten.
static func _equation_of_time(day: int) -> float:
	var angle: float = TAU * (day - 81) / 365.0
	return 9.87 * sin(2.0 * angle) - 7.53 * cos(angle) - 1.5 * sin(angle)


static func _hour_angle(day: int, hours: float) -> float:
	var solar: float = (
		hours - utc_offset(day) + LONGITUDE / 15.0 + _equation_of_time(day) / 60.0
	)
	return (solar - 12.0) * 15.0


static func _horizontal(hour_angle: float, declination: float) -> Vector2:
	var hour: float = deg_to_rad(hour_angle)
	var tilt: float = deg_to_rad(declination)
	var latitude: float = deg_to_rad(LATITUDE)
	var elevation: float = asin(
		sin(latitude) * sin(tilt) + cos(latitude) * cos(tilt) * cos(hour)
	)
	var azimuth: float = atan2(
		-sin(hour) * cos(tilt), sin(tilt) * cos(latitude) - cos(tilt) * cos(hour) * sin(latitude)
	)
	return Vector2(rad_to_deg(elevation), fposmod(rad_to_deg(azimuth), 360.0))
