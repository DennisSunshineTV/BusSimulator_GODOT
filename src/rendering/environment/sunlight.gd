class_name Sunlight
extends RefCounted
## Berechnet Farbe und Stärke des direkten Sonnenlichts aus dem Sonnenstand.
##
## Grundlage ist die Abschwächung nach Beer-Lambert entlang des Wegs durch die
## Atmosphäre. Tiefe Sonne wird dadurch von selbst schwächer und rötlicher.

## Optische Dicke im Zenit für Rot, Grün und Blau (Luft plus leichter Dunst).
const _OPTICAL_DEPTH: Vector3 = Vector3(0.1, 0.135, 0.21)
const _DISC_RADIUS_DEGREES: float = 0.27


## Relative Luftmasse nach Kasten und Young (1989). 1 im Zenit, rund 38 am Horizont.
static func air_mass(elevation_degrees: float) -> float:
	var elevation: float = maxf(elevation_degrees, 0.0)
	return 1.0 / (sin(deg_to_rad(elevation)) + 0.50572 * pow(elevation + 6.07995, -1.6364))


## Durchlässigkeit der Atmosphäre je Farbkanal (linear, 0–1).
static func transmittance(elevation_degrees: float) -> Vector3:
	var path: Vector3 = _OPTICAL_DEPTH * air_mass(elevation_degrees)
	return Vector3(exp(-path.x), exp(-path.y), exp(-path.z))


## Lichtfarbe auf den hellsten Kanal normiert, im sRGB-Raum der Godot-Lichter.
static func color(elevation_degrees: float) -> Color:
	var light: Vector3 = transmittance(elevation_degrees)
	light /= maxf(light.x, maxf(light.y, light.z))
	return Color(light.x, light.y, light.z).linear_to_srgb()


## Relative Stärke (0–1), blendet beim Untergang der Sonnenscheibe weich aus.
static func intensity(elevation_degrees: float) -> float:
	var light: Vector3 = transmittance(elevation_degrees)
	var visible_disc: float = smoothstep(
		-_DISC_RADIUS_DEGREES, _DISC_RADIUS_DEGREES, elevation_degrees
	)
	return maxf(light.x, maxf(light.y, light.z)) * visible_disc
