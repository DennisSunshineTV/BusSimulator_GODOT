class_name TripReport
extends RefCounted
## Auswertung einer Fahrt: Pünktlichkeit, Fahrweise, Halteposition, Tempo.


class StopRecord:
	extends RefCounted
	var stop: LineStop
	## Zeiten in Minuten nach Mitternacht.
	var planned: float
	var actual: float = NAN
	var boarded: int = 0
	var alighted: int = 0
	## Abstand der vorderen Tür vom Haltepunkt und Spalt zum Bordstein in Metern.
	var along: float = NAN
	var gap: float = NAN
	## Vorbeigefahren, obwohl jemand ein- oder aussteigen wollte.
	var was_missed: bool = false

	func was_served() -> bool:
		return not is_nan(along)

	func delay() -> float:
		return actual - planned


enum Part { PUNCTUALITY, COMFORT, STOPPING, SPEED }

const PART_NAMES: PackedStringArray = ["Pünktlichkeit", "Fahrweise", "Haltestellen", "Tempo"]
const GRADES: PackedStringArray = ["Übungsfahrt", "Ausbaufähig", "Solide", "Gut", "Ausgezeichnet"]
const _WEIGHTS: PackedFloat32Array = [0.3, 0.3, 0.25, 0.15]
## Punkte, ab denen es zwei, drei, vier und fünf Sterne gibt.
const _STARS: Array[float] = [40.0, 60.0, 75.0, 90.0]

var trip: Trip
var records: Array[StopRecord] = []
var events: Dictionary[RideMonitor.Kind, int] = {}
var distance_km: float = 0.0
var passengers: int = 0


static func create(p_trip: Trip) -> TripReport:
	var report: TripReport = TripReport.new()
	report.trip = p_trip
	for index: int in p_trip.route.stops.size():
		var record: StopRecord = StopRecord.new()
		record.stop = p_trip.route.stops[index]
		record.planned = p_trip.planned(index)
		report.records.append(record)
	return report


## Punkte von 0 bis 100 für einen Teil der Bewertung.
func score(part: Part) -> float:
	match part:
		Part.PUNCTUALITY:
			var last: StopRecord = records[-1]
			return _mean(records.map(func(record: StopRecord) -> float: return _punctuality(record, record == last)))
		Part.COMFORT:
			var faults: float = (
				_count(RideMonitor.Kind.HARD_BRAKE) * 1.2 + _count(RideMonitor.Kind.HARD_START)
				+ _count(RideMonitor.Kind.FAST_CORNER)
			)
			return clampf(100.0 - faults * 34.0 / maxf(distance_km, 2.0), 0.0, 100.0)
		Part.STOPPING:
			return _mean(records.map(_stopping))
	return clampf(100.0 - _count(RideMonitor.Kind.SPEEDING) * 60.0 / maxf(distance_km, 2.0), 0.0, 100.0)


func total() -> float:
	var result: float = 0.0
	for part: int in Part.size():
		result += score(part as Part) * _WEIGHTS[part]
	return result


## Ein bis fünf Sterne.
func stars() -> int:
	var points: float = total()
	return 1 + _STARS.filter(func(least: float) -> bool: return points >= least).size()


func grade() -> String:
	return GRADES[stars() - 1]


func _count(kind: RideMonitor.Kind) -> int:
	return events.get(kind, 0)


## Zwei Minuten Verspätung gelten als pünktlich. Zu frühe Abfahrt lässt Fahrgäste stehen; an der
## letzten Haltestelle schadet es niemandem, früher da zu sein.
static func _punctuality(record: StopRecord, is_last: bool) -> float:
	if is_nan(record.actual):
		return NAN
	var delay: float = record.delay()
	if delay < 0.0 and not is_last:
		return clampf(100.0 + (delay + 0.5) * 60.0, 0.0, 100.0)
	return clampf(100.0 - (delay - 2.0) * 14.0, 0.0, 100.0)


static func _stopping(record: StopRecord) -> float:
	if record.was_missed:
		return 0.0
	if not record.was_served():
		return NAN
	var along: float = clampf(1.0 - (absf(record.along) - 0.8) / 4.0, 0.3, 1.0)
	var gap: float = clampf(1.0 - (absf(record.gap) - 0.35) / 1.2, 0.2, 1.0)
	return 100.0 * along * gap


## Mittelwert ohne Halte, die nicht zählen.
static func _mean(values: Array) -> float:
	var total_value: float = 0.0
	var count: int = 0
	for value: float in values:
		if not is_nan(value):
			total_value += value
			count += 1
	return total_value / count if count > 0 else 100.0
