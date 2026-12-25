class_name WorldViews
extends RefCounted
## Prüfansichten der Spielwelt: typische Orte, an denen sich Bilder vor und nach einer Änderung
## vergleichen lassen, und die Messfahrt der freien Kamera.

const _START_STOP: String = "Plaidter Straße"
const _SUN: float = 215.0

var _data: WorldData


func _init(data: WorldData) -> void:
	_data = data


func all() -> Array[TestView]:
	return [
		_at_stop("street", _START_STOP, 1),
		start(),
		_view("junction", Vector2(-2415, 565), 32.0, Vector2(-2452, 515), 0.0),
		_view("rural", Vector2(-1190, 755), 3.0, Vector2(-1250, 790), 1.0, 235.0),
		_view("church", Vector2(2590, -640), 14.0, Vector2(2530, -690), 3.0, 200.0),
		_view("interchange", Vector2(3300, -120), 130.0, Vector2(3950, -600), 0.0),
		_view("panorama", Vector2(-1500, 900), 90.0, Vector2(-2700, 500), 0.0, 230.0),
		_view("forest", Vector2(-4085, 755), 2.4, Vector2(-4061, 782), 2.0),
		_view("parking", Vector2(-2075, 125), 1.7, Vector2(-2060, 112), 1.0),
		_view("works", Vector2(-1700, 480), 50.0, Vector2(-1450, 330), 0.0),
		_view("shops", Vector2(-2486, 533), 2.6, Vector2(-2499, 532), 2.0, 100.0),
		_view("playground", Vector2(-2300, 605), 2.4, Vector2(-2285, 620), 1.0),
		_view("cemetery", Vector2(-2790, 290), 14.0, Vector2(-2745, 265), 0.0, 160.0),
		_view("court", Vector2(2100, 125), 4.0, Vector2(2100, 145), 0.5),
		_at_bridge("bridge"),
		_at_stream("stream", Vector2(-4061, 782)),
		_at_point("town_sign", WorldTypes.PointKind.CITY_LIMIT, 0, 9.0),
		_at_point("speed_sign", WorldTypes.PointKind.SPEED_LIMIT, 1, 8.0),
		_at_point("street_sign", WorldTypes.PointKind.STREET_NAME, 4, 5.0),
		_at_point("give_way", WorldTypes.PointKind.GIVE_WAY, 3, 9.0),
		_at_point("power", WorldTypes.PointKind.POWER_TOWER, 6, 70.0),
		_at_shelter("shelter"),
	]


## Startansicht der freien Kamera.
func start() -> TestView:
	return _at_stop("stop", _START_STOP, 0)


## Kamerafahrt mit 100 km/h quer durch Ochtendung, nach so vielen Sekunden.
func on_benchmark(seconds: float) -> TestView:
	const SPEED: float = 27.8
	var direction: Vector2 = Vector2(0.94, -0.34).normalized()
	var from: Vector2 = Vector2(-2750.0, 640.0) + direction * SPEED * seconds
	return _view("benchmark", from, 6.0, from + direction * 60.0, 3.0)


## Blick entlang der Straße an der [param number]-ten Haltestelle dieses Namens.
func _at_stop(id: String, stop_name: String, number: int) -> TestView:
	var found: int = 0
	for stop: BusStop in _data.bus_stops:
		if stop.name != stop_name:
			continue
		if found == number:
			var toward: Vector3 = Vector3(stop.facing.x, 0.0, stop.facing.y)
			var along: Vector3 = toward.cross(Vector3.UP)
			return TestView.new(
				id, stop.position + toward * 2.2 + along * 14.0 + Vector3.UP * 2.1,
				stop.position + toward * 1.2 - along * 30.0 + Vector3.UP * 1.4, _SUN
			)
		found += 1
	return _view(id, Vector2(-2418, 500), 2.0, Vector2(-2480, 540), 1.0)


## Blick auf das [param number]-te Objekt einer Art, von vorn aus [param distance] Metern.
func _at_point(id: String, kind: WorldTypes.PointKind, number: int, distance: float) -> TestView:
	var found: Array[WorldPoint] = _data.points.filter(
		func(point: WorldPoint) -> bool: return point.kind == kind
	)
	var point: WorldPoint = found[mini(number, found.size() - 1)]
	var front: Vector2 = point.facing.normalized() if point.facing.length() > 0.1 else Vector2.DOWN
	var place: Vector2 = Vector2(point.position.x, point.position.z)
	var from: Vector2 = place + front.rotated(0.35) * distance
	return _view(id, from, 2.2 + distance * 0.02, place, 2.2 + distance * 0.12, _sun_behind(front))


## Sonne im Rücken des Betrachters, innerhalb des Tagbogens.
func _sun_behind(front: Vector2) -> float:
	return clampf(rad_to_deg(atan2(front.x, -front.y)), 110.0, 250.0) if front.y > 0.0 else 180.0


## Schräger Blick auf die längste Brücke.
func _at_bridge(id: String) -> TestView:
	var longest: RoadSegment = null
	for road: RoadSegment in _data.roads:
		if road.bridge and road.is_drivable() and (longest == null or road.length() > longest.length()):
			longest = road
	var middle: Vector3 = longest.points[floori(longest.points.size() * 0.5)]
	var along: Vector3 = (longest.points[-1] - longest.points[0]).normalized()
	var side: Vector3 = along.cross(Vector3.UP)
	return TestView.new(id, middle + side * 38.0 + along * 30.0 + Vector3.UP * 7.0, middle, 200.0)


## Bach in offener Wiese; im Wald verdecken Sträucher die Sicht.
func _at_stream(id: String, near: Vector2) -> TestView:
	const OPEN_REACH: float = 14.0
	var best: Vector3 = Vector3.INF
	for line: LinearFeature in _data.linear_features:
		if line.kind != WorldTypes.LineKind.STREAM:
			continue
		for point: Vector3 in line.points:
			var place: Vector2 = Vector2(point.x, point.z)
			if place.distance_to(near) >= Vector2(best.x, best.z).distance_to(near):
				continue
			var is_open: bool = true
			for corner: Vector2 in [Vector2.ZERO, Vector2.ONE, -Vector2.ONE] as Array[Vector2]:
				is_open = is_open and (
					_data.ground_at(place + corner * OPEN_REACH) == WorldTypes.Ground.MEADOW
				)
			if is_open:
				best = point
	var center: Vector2 = Vector2(best.x, best.z)
	return _view(id, center + Vector2(7.0, 5.0), 1.8, center, 0.0, 200.0)


func _at_shelter(id: String) -> TestView:
	for stop: BusStop in _data.bus_stops:
		if stop.shelter:
			var toward: Vector3 = Vector3(stop.facing.x, 0.0, stop.facing.y)
			var along: Vector3 = Vector3.UP.cross(toward)
			return TestView.new(
				id, stop.position + toward * 5.0 - along * 3.0 + Vector3.UP * 1.8,
				stop.position - toward * 2.0 + along * 2.5 + Vector3.UP * 1.1, _sun_behind(stop.facing)
			)
	return _at_stop(id, _START_STOP, 0)


## Blick zwischen zwei Orten mit Höhen über dem Gelände.
func _view(
	id: String, from: Vector2, height: float, to: Vector2, target_height: float, sun: float = _SUN
) -> TestView:
	return TestView.new(id, _above(from, height), _above(to, target_height), sun)


func _above(place: Vector2, height: float) -> Vector3:
	return Vector3(place.x, _data.height_at(place) + height, place.y)
