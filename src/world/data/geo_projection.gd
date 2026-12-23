class_name GeoProjection
extends RefCounted
## Rechnet geografische Koordinaten (WGS 84) in lokale Meter um.
##
## Transversale Mercator-Abbildung mit Mittelmeridian im Weltursprung. Für wenige
## Kilometer Ausdehnung liegt der Maßstabsfehler unter einem Millimeter pro Kilometer.
## X zeigt nach Osten, Y (Vector2) bzw. Z (Vector3) nach Süden.

const _SEMI_MAJOR: float = 6378137.0
const _FLATTENING: float = 1.0 / 298.257223563

var origin_latitude: float
var origin_longitude: float

var _eccentricity_squared: float = _FLATTENING * (2.0 - _FLATTENING)
var _origin_arc: float


func _init(latitude: float, longitude: float) -> void:
	origin_latitude = latitude
	origin_longitude = longitude
	_origin_arc = _meridian_arc(deg_to_rad(latitude))


## Lokale Position in Metern: x = Osten, y = Süden.
func project(latitude: float, longitude: float) -> Vector2:
	var phi: float = deg_to_rad(latitude)
	var e2: float = _eccentricity_squared
	var second: float = e2 / (1.0 - e2)
	var normal_radius: float = _SEMI_MAJOR / sqrt(1.0 - e2 * sin(phi) ** 2)
	var t: float = tan(phi) ** 2
	var c: float = second * cos(phi) ** 2
	var a: float = deg_to_rad(longitude - origin_longitude) * cos(phi)
	var east: float = normal_radius * (a + (1.0 - t + c) * a ** 3 / 6.0)
	var north: float = (
		_meridian_arc(phi) - _origin_arc
		+ normal_radius * tan(phi) * (a ** 2 / 2.0 + (5.0 - t + 9.0 * c) * a ** 4 / 24.0)
	)
	return Vector2(east, -north)


## Länge des Meridianbogens vom Äquator bis zur Breite [param phi] (Bogenmaß).
func _meridian_arc(phi: float) -> float:
	var e2: float = _eccentricity_squared
	var e4: float = e2 * e2
	var e6: float = e4 * e2
	return _SEMI_MAJOR * (
		(1.0 - e2 / 4.0 - 3.0 * e4 / 64.0 - 5.0 * e6 / 256.0) * phi
		- (3.0 * e2 / 8.0 + 3.0 * e4 / 32.0 + 45.0 * e6 / 1024.0) * sin(2.0 * phi)
		+ (15.0 * e4 / 256.0 + 45.0 * e6 / 1024.0) * sin(4.0 * phi)
		- (35.0 * e6 / 3072.0) * sin(6.0 * phi)
	)


## Umkehrung von [method project]: Breite (x) und Länge (y) in Grad.
func unproject(local: Vector2) -> Vector2:
	const DEGREES_PER_METER: float = 1.0 / 111320.0
	var latitude: float = origin_latitude
	var longitude: float = origin_longitude
	for _iteration: int in 4:
		var error: Vector2 = local - project(latitude, longitude)
		latitude -= error.y * DEGREES_PER_METER
		longitude += error.x * DEGREES_PER_METER / cos(deg_to_rad(latitude))
	return Vector2(latitude, longitude)
