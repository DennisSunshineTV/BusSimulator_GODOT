class_name GroundCondition
extends RefCounted
## Nässe, Pfützen und Schnee am Boden. Sie folgen dem Wetter mit Verzögerung.

const _SOAK_SECONDS: float = 240.0
const _PUDDLE_SECONDS: float = 1500.0
const _DRY_SECONDS: float = 2700.0
const _SNOW_SECONDS: float = 2400.0
const _MELT_SECONDS: float = 5400.0
## So viel Schnee bleibt auf befahrenen Straßen höchstens liegen.
const _ROAD_SHARE: float = 0.75
const _WET_GRIP: float = 0.74
const _FLOODED_GRIP: float = 0.62
const _SNOW_GRIP: float = 0.36

## Alle Werte von 0 bis 1.
var wetness: float = 0.0
var puddles: float = 0.0
var snow: float = 0.0
## Schnee auf Fahrbahnen; Verkehr und Streusalz halten ihn dünner als im Feld.
var road_snow: float = 0.0


## Schreibt den Zustand fort. [param warmth] ist die Temperatur in Grad Celsius,
## [param sunshine] die Stärke der Sonne von 0 bis 1.
func advance(seconds: float, weather: Weather, warmth: float, sunshine: float) -> void:
	var melting: float = 0.0
	if weather.snowfall > 0.02 and warmth < 1.5:
		snow = _toward(snow, 1.0, seconds * weather.snowfall / _SNOW_SECONDS)
		road_snow = _toward(
			road_snow, _ROAD_SHARE * weather.snowfall, seconds * weather.snowfall / _SNOW_SECONDS
		)
	else:
		var rate: float = (
			(clampf(warmth, 0.0, 12.0) * 0.12 + sunshine * 0.4 + weather.rain * 2.0) / _MELT_SECONDS
		)
		melting = minf(snow, rate * seconds)
		snow -= melting
		# Geräumte Straßen tauen zuerst ab, auch leicht unter null.
		road_snow = maxf(0.0, road_snow - seconds * (rate * 3.0 + 0.5 / _MELT_SECONDS))
	var moisture: float = minf(1.0, weather.rain * 3.0)
	if snow > 0.05 and warmth > -3.0:
		moisture = maxf(moisture, 0.7)
	if weather.visibility < 1000.0:
		moisture = maxf(moisture, 0.3)
	if moisture > wetness:
		wetness = _toward(wetness, moisture, seconds / _SOAK_SECONDS)
	else:
		var drying: float = (0.4 + sunshine * 1.2 + clampf(warmth, 0.0, 25.0) * 0.03) / _DRY_SECONDS
		wetness = maxf(moisture, wetness - drying * seconds)
	var flooding: float = clampf(weather.rain * 1.4, 0.0, 1.0) if weather.rain > 0.05 else 0.0
	flooding = maxf(flooding, 0.3 if melting > 0.0 else 0.0)
	if flooding > puddles:
		puddles = _toward(puddles, flooding, seconds * (0.4 + weather.rain) / _PUDDLE_SECONDS)
	else:
		puddles = maxf(flooding, puddles - seconds * 0.5 / _DRY_SECONDS)
	puddles = minf(puddles, wetness)


static func _toward(value: float, target: float, step: float) -> float:
	return minf(value + step, target) if value < target else value


## Zustand, als herrschte das Wetter schon seit Stunden.
func settle(weather: Weather, warmth: float) -> void:
	wetness = 0.0
	puddles = 0.0
	snow = 0.0
	road_snow = 0.0
	advance(6.0 * 3600.0, weather, warmth, 0.0)


## Haftung der Fahrbahn gegenüber trockenem Asphalt.
func grip() -> float:
	var wet: float = lerpf(1.0, _WET_GRIP, smoothstep(0.05, 0.6, wetness))
	wet = lerpf(wet, _FLOODED_GRIP, smoothstep(0.5, 1.0, puddles))
	return lerpf(wet, _SNOW_GRIP, smoothstep(0.05, 0.5, road_snow))


## Haftung neben der Fahrbahn gegenüber trockener Wiese.
func field_grip() -> float:
	return lerpf(lerpf(1.0, 0.7, wetness), 0.55, smoothstep(0.1, 0.6, snow))
