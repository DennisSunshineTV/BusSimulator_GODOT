class_name SweptPath
extends RefCounted
## Fahrschlauch eines Busses: wo seine Achsen und Überhänge laufen, während die Vorderachse einer
## Linie folgt. In Kurven rückt jeder weitere Wagen mehr nach innen.


## Wagenteil, geführt an der Vorderachse oder an seinem Gelenk.
class Car:
	extends RefCounted
	var pivot: Vector2
	var heading: Vector2
	## Abstand des Drehpunkts hinter der Vorderachse.
	var behind: float
	## Vom Drehpunkt bis zur festen Achse und bis zum nächsten Gelenk.
	var base: float
	var to_joint: float = 0.0
	var follow_ratio: float


## Stelle am Bus, die Platz braucht.
class Spot:
	extends RefCounted
	var car: Car
	## Abstand hinter der Vorderachse, beim vorderen Überhang negativ.
	var behind: float
	var is_axle: bool

	func _init(p_car: Car, p_behind: float, p_is_axle: bool) -> void:
		car = p_car
		behind = p_behind
		is_axle = p_is_axle

	func place() -> Vector2:
		return car.pivot - car.heading * (behind - car.behind)

	func right() -> Vector2:
		return Vector2(-car.heading.y, car.heading.x)


const _STEP: float = 0.5

## Vorderer Überhang, alle Achsen und das Heck.
var spots: Array[Spot] = []

var _cars: Array[Car] = []


## Stellt den Bus gestreckt auf, die Vorderachse an [param front].
func _init(spec: BusSpec, front: Vector2, heading: Vector2) -> void:
	var lead: float = spec.segments[0].axles[0].station
	for segment: BusSpec.Segment in spec.segments:
		var is_first: bool = _cars.is_empty()
		var car: Car = Car.new()
		car.behind = 0.0 if is_first else segment.joint_station - lead
		car.pivot = front - heading * car.behind
		car.heading = heading
		car.base = (spec.fixed_axle_station() if is_first else segment.axles[0].station) - lead - car.behind
		car.follow_ratio = segment.axles[0].follow_ratio
		if is_first:
			spots.append(Spot.new(car, segment.front - lead, false))
		else:
			_cars[-1].to_joint = car.behind - _cars[-1].behind
		for axle: BusSpec.Axle in segment.axles:
			spots.append(Spot.new(car, axle.station - lead, true))
		_cars.append(car)
	spots.append(Spot.new(_cars[-1], spec.segments[-1].back - lead, false))


## Rückt die Vorderachse bis [param front] vor und zieht alle Wagen nach.
func advance(front: Vector2) -> void:
	var from: Vector2 = _cars[0].pivot
	var steps: int = maxi(ceili(from.distance_to(front) / _STEP), 1)
	for step: int in range(1, steps + 1):
		_pull(from.lerp(front, step / float(steps)))


func _pull(front: Vector2) -> void:
	var place: Vector2 = front
	var ahead: Vector2 = Vector2.ZERO
	for car: Car in _cars:
		var steer: float = ahead.angle_to(car.heading) * car.follow_ratio
		# Die Achse rollt nur dorthin, wohin ihre Räder zeigen; daraus folgt, wie weit sich der Wagen dreht.
		var across: Vector2 = Vector2(-car.heading.y, car.heading.x).rotated(steer)
		car.heading = car.heading.rotated((place - car.pivot).dot(across) / (car.base * cos(steer)))
		car.pivot = place
		place -= car.heading * car.to_joint
		ahead = car.heading
