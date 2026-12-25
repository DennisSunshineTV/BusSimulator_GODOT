class_name RoadWatch
extends RefCounted
## Weiß, auf welcher Straße der Bus gerade fährt: Name und Tempolimit.

const _SECONDS: float = 0.4
const _REACH: float = 7.0
## So sehr muss die Straße in Fahrtrichtung liegen; an Kreuzungen zählt keine Querstraße.
const _LEAST_ALONG: float = 0.8

var street: String = ""
## In km/h; 0 abseits der Straßen.
var limit: int = 0

var _bus: Bus
var _index: WorldIndex
var _age: float = _SECONDS


static func create(bus: Bus, index: WorldIndex) -> RoadWatch:
	var watch: RoadWatch = RoadWatch.new()
	watch._bus = bus
	watch._index = index
	return watch


func update(delta: float) -> void:
	_age += delta
	if _age < _SECONDS:
		return
	_age = 0.0
	var frame: Transform3D = _bus.sections[0].global_transform
	var spot: RoadSpot = _index.road_spot(Vector2(frame.origin.x, frame.origin.z), _REACH)
	if spot == null:
		street = ""
		limit = 0
	elif absf(spot.heading().dot(frame.basis.z)) > _LEAST_ALONG:
		var segment: RoadSegment = spot.geometry.segment
		street = segment.name if not segment.name.is_empty() else segment.ref
		limit = segment.speed_limit
