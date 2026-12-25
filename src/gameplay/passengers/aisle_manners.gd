class_name AisleManners
extends RefCounted
## Rücksicht im Bus: Wer im Gang warten muss und wie sich Stehende und Vorbeigehende
## aneinander vorbeischieben.

## So dicht folgt niemand dem Vordermann.
const _GAP: float = 0.58
## Ab dieser Entfernung weichen beide einander aus, seitlich in Metern.
const _REACH: float = 0.85
const _WALKER_STEP: float = 0.17
const _STANDING_STEP: float = 0.15
## Wer weiter außen steht, ist dem Gang nicht im Weg.
const _AISLE: float = 0.3


## Ob ein anderer dicht vor [param passenger] geht oder steht. Wer später kam, wartet.
static func is_blocked(passenger: Passenger, everyone: Array[Passenger]) -> bool:
	if not passenger.walker.is_walking() or not passenger.person.is_inside:
		return false
	var heading: Vector3 = passenger.walker.heading()
	for other: Passenger in everyone:
		if other == passenger or other.person.get_parent() != passenger.person.get_parent():
			continue
		if other.stage in [Passenger.Stage.RIDING, Passenger.Stage.SITTING_DOWN, Passenger.Stage.WAITING, Passenger.Stage.AWAY]:
			continue
		var away: Vector3 = other.person.position - passenger.person.position
		if away.length_squared() > _GAP * _GAP or away.dot(heading) < 0.2:
			continue
		var is_facing: bool = other.walker.is_walking() and away.dot(other.walker.heading()) < -0.2
		if not is_facing or everyone.find(other) < everyone.find(passenger):
			return true
	return false


## Wer gerade durch den Bus geht.
static func walkers_in(everyone: Array[Passenger]) -> Array[Passenger]:
	return everyone.filter(func(passenger: Passenger) -> bool:
		return passenger.person.is_inside and passenger.walker.is_walking()
	)


## Wie weit [param passenger] zur Seite tritt, quer im Bus und positiv nach rechts.
static func sidestep(passenger: Passenger, everyone: Array[Passenger], walkers: Array[Passenger]) -> float:
	if walkers.is_empty() or not passenger.person.is_inside:
		return 0.0
	if _stands_in_aisle(passenger):
		var room: float = _nearness(passenger, walkers)
		return signf(passenger.person.position.x) * _STANDING_STEP * room
	if not passenger.walker.is_walking() or absf(passenger.person.position.x) > _AISLE:
		return 0.0
	var result: float = 0.0
	var most: float = 0.0
	for other: Passenger in everyone:
		if not _stands_in_aisle(other):
			continue
		var near: float = _nearness(passenger, [other])
		if near > most:
			most = near
			result = -signf(other.person.position.x) * _WALKER_STEP * near
	return result


static func _stands_in_aisle(passenger: Passenger) -> bool:
	return (
		passenger.stage == Passenger.Stage.RIDING and not passenger.place.is_seat
		and absf(passenger.person.position.x) < _AISLE
	)


## 0 außer Reichweite bis 1 auf gleicher Höhe mit dem Nächsten.
static func _nearness(passenger: Passenger, others: Array[Passenger]) -> float:
	var result: float = 0.0
	for other: Passenger in others:
		if other.person.get_parent() == passenger.person.get_parent():
			var away: float = absf(other.person.position.z - passenger.person.position.z)
			result = maxf(result, smoothstep(_REACH, _REACH * 0.4, away))
	return result
