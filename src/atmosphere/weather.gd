class_name Weather
extends RefCounted
## Zustand der Luft: Bewölkung, Niederschlag, Sicht und Wind. Zwei Zustände lassen sich
## stufenlos mischen, daraus entstehen alle Wetterwechsel.

enum Kind { CLEAR, FAIR, OVERCAST, RAIN, DOWNPOUR, FOG, SNOW }

const NAMES: PackedStringArray = [
	"Sonnig", "Wechselnd bewölkt", "Bedeckt", "Regen", "Starkregen", "Nebel", "Schnee",
]

## Bedeckter Anteil des Himmels, 0 bis 1.
var cloud_cover: float = 0.0
## Mächtigkeit der Wolken, 0 bis 1; dichte Wolken sind unten dunkler.
var cloud_depth: float = 0.3
## Stärke des Regens und des Schneefalls, 0 bis 1.
var rain: float = 0.0
var snowfall: float = 0.0
## Sichtweite in Metern.
var visibility: float = 45000.0
## Höhe der Dunstschicht in Metern.
var haze_height: float = 900.0
var wind: float = 2.8
## Abweichung von der jahreszeitlichen Temperatur.
var temperature_shift: float = 0.0


static func create(kind: Kind) -> Weather:
	var weather: Weather = Weather.new()
	match kind:
		Kind.CLEAR:
			weather.cloud_cover = 0.12
			weather.visibility = 55000.0
			weather.cloud_depth = 0.15
			weather.temperature_shift = 2.0
		Kind.FAIR:
			weather.cloud_cover = 0.5
			weather.cloud_depth = 0.5
			weather.wind = 4.5
		Kind.OVERCAST:
			weather.cloud_cover = 0.97
			weather.cloud_depth = 0.6
			weather.visibility = 18000.0
			weather.temperature_shift = -1.5
		Kind.RAIN:
			weather.cloud_cover = 1.0
			weather.cloud_depth = 0.8
			weather.rain = 0.45
			weather.visibility = 5000.0
			weather.wind = 5.0
			weather.temperature_shift = -2.5
		Kind.DOWNPOUR:
			weather.cloud_cover = 1.0
			weather.cloud_depth = 1.0
			weather.rain = 1.0
			weather.visibility = 1600.0
			weather.wind = 8.5
			weather.temperature_shift = -4.0
		Kind.FOG:
			weather.cloud_cover = 0.75
			weather.cloud_depth = 0.3
			weather.visibility = 170.0
			weather.haze_height = 140.0
			weather.wind = 0.6
			weather.temperature_shift = -3.0
		Kind.SNOW:
			weather.cloud_cover = 1.0
			weather.cloud_depth = 0.6
			weather.snowfall = 0.75
			weather.visibility = 1400.0
			weather.wind = 3.2
			weather.temperature_shift = -4.0
	return weather


func copy() -> Weather:
	return mix(self, self, 0.0)


static func mix(from: Weather, to: Weather, share: float) -> Weather:
	var result: Weather = Weather.new()
	result.cloud_cover = lerpf(from.cloud_cover, to.cloud_cover, share)
	result.cloud_depth = lerpf(from.cloud_depth, to.cloud_depth, share)
	# Niederschlag beginnt erst, wenn sich der Himmel zugezogen hat.
	var late: float = smoothstep(0.45, 1.0, share)
	var early: float = smoothstep(0.0, 0.55, share)
	result.rain = lerpf(from.rain, to.rain, late if to.rain > from.rain else early)
	result.snowfall = lerpf(
		from.snowfall, to.snowfall, late if to.snowfall > from.snowfall else early
	)
	# Sichtweiten mischen sich über die Trübung, sonst käme Nebel schlagartig.
	result.visibility = 1.0 / lerpf(1.0 / from.visibility, 1.0 / to.visibility, share)
	result.haze_height = lerpf(from.haze_height, to.haze_height, share)
	result.wind = lerpf(from.wind, to.wind, share)
	result.temperature_shift = lerpf(from.temperature_shift, to.temperature_shift, share)
	return result


## Trübung der Luft je Meter; bei der Sichtweite bleiben 2 % Kontrast.
func extinction() -> float:
	return 3.912 / visibility
