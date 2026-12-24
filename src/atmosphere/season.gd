class_name Season
extends RefCounted
## Jahreszeiten mit Stichtag und dem Zustand der Pflanzenwelt.

enum Id { SPRING, SUMMER, AUTUMN, WINTER }

const NAMES: PackedStringArray = ["Frühling", "Sommer", "Herbst", "Winter"]
## Tag im Jahr, an dem eine Fahrt in dieser Jahreszeit beginnt.
const DAYS: PackedInt32Array = [120, 180, 296, 31]
const DAYS_PER_YEAR: int = 365


static func of(day: int) -> Id:
	if day >= 60 and day < 152:
		return Id.SPRING
	if day >= 152 and day < 244:
		return Id.SUMMER
	return Id.AUTUMN if day >= 244 and day < 335 else Id.WINTER


## Anteil der Blätter, die an Laubgehölzen hängen.
static func leaf_share(day: int) -> float:
	return smoothstep(88.0, 122.0, day) * (1.0 - smoothstep(288.0, 330.0, day))


## Herbstfärbung des Laubs.
static func autumn_color(day: int) -> float:
	return smoothstep(262.0, 298.0, day)


## Wie matt und braun Gras und Kraut sind.
static func dormancy(day: int) -> float:
	return maxf(smoothstep(290.0, 340.0, day), 1.0 - smoothstep(60.0, 105.0, day))


## Frisches Grün junger Wiesen im späten Frühjahr.
static func freshness(day: int) -> float:
	return smoothstep(92.0, 120.0, day) * (1.0 - smoothstep(140.0, 178.0, day))


## Mittlere Tagestemperatur in Grad Celsius.
static func mean_temperature(day: int) -> float:
	return 10.3 - 9.2 * cos(TAU * (day - 18) / DAYS_PER_YEAR)
