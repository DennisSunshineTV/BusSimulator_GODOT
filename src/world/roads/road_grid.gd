class_name RoadGrid
extends CellGrid
## Suchraster über alle Straßenabschnitte.

## Je Abschnitt Anfang, Ende, Nummer der Straße, Nummer des hinteren Punkts und Straßenklasse.
var from: PackedVector2Array = []
var to: PackedVector2Array = []
var roads: PackedInt32Array = []
var steps: PackedInt32Array = []
var _classes: PackedByteArray = []
## Größte halbe Breite je Abschnitt.
var _halves: PackedFloat32Array = []
var _geometries: Array[RoadGeometry] = []


static func of(geometries: Array[RoadGeometry]) -> RoadGrid:
	var grid: RoadGrid = RoadGrid.new()
	grid._geometries = geometries
	var boxes: Array[Rect2] = []
	for number: int in geometries.size():
		var points: PackedVector3Array = geometries[number].points
		for step: int in range(1, points.size()):
			var a: Vector2 = Vector2(points[step - 1].x, points[step - 1].z)
			var b: Vector2 = Vector2(points[step].x, points[step].z)
			grid.from.append(a)
			grid.to.append(b)
			grid.roads.append(number)
			grid.steps.append(step)
			grid._classes.append(geometries[number].segment.road_class)
			grid._halves.append(maxf(geometries[number].halves[step - 1], geometries[number].halves[step]))
			boxes.append(Rect2(a, Vector2.ZERO).expand(b))
	grid._fill(boxes)
	return grid


## Nummer des nächsten Abschnitts näher als [param reach], sonst -1. Straßen unterhalb von
## [param lowest] zählen nicht. Mit [param height] gilt der Abstand im Raum, sonst der waagerechte.
## Bei gleichem Abstand gewinnt die kleinere Nummer.
func nearest(
	place: Vector2, reach: float, lowest: WorldTypes.RoadClass, height: float = NAN
) -> int:
	var best: float = reach
	var found: int = -1
	var cells: Rect2i = _cells_of(Rect2(place, Vector2.ZERO).grow(reach))
	for row: int in range(cells.position.y, cells.end.y):
		var first: int = row * _columns
		for cell: int in range(first + cells.position.x, first + cells.end.x):
			for at: int in range(_starts[cell], _starts[cell + 1]):
				var number: int = _items[at]
				if _classes[number] > lowest:
					continue
				var distance: float = Geometry2D.get_closest_point_to_segment(
					place, from[number], to[number]
				).distance_to(place)
				if distance < best and not is_nan(height):
					distance = Vector2(distance, spot_on(number, place).at(0.0, 0.0).y - height).length()
				if distance < best or (distance == best and number < found):
					best = distance
					found = number
	return found


## Stelle auf Abschnitt [param number], die [param place] am nächsten liegt.
func spot_on(number: int, place: Vector2) -> RoadSpot:
	var closest: Vector2 = Geometry2D.get_closest_point_to_segment(place, from[number], to[number])
	var step: int = steps[number]
	var spot: RoadSpot = RoadSpot.new()
	spot.number = roads[number]
	spot.geometry = _geometries[spot.number]
	spot.distance = lerpf(
		spot.geometry.distances[step - 1], spot.geometry.distances[step],
		from[number].distance_to(closest) / maxf(from[number].distance_to(to[number]), 0.001)
	)
	var side: Vector2 = Vector2(spot.geometry.sides[step].x, spot.geometry.sides[step].z)
	spot.offset = (place - closest).dot(side)
	# An Knicken steht der Versatz schräg zur Querrichtung; es zählt der wahre Abstand. Nur
	# hinter den Straßenenden bleibt die Projektion.
	if spot.distance > 0.01 and spot.distance < spot.geometry.length() - 0.01:
		var distance: float = closest.distance_to(place)
		spot.offset = distance if spot.offset >= 0.0 else -distance
	return spot


## Andere Straße als [param own], auf deren Fahrbahn oder höchstens [param gap] Meter daneben
## [param place] liegt, sonst [code]null[/code]. Der Höhenunterschied darf [param level] betragen.
func lane_at(place: Vector3, own: RoadGeometry, level: float, gap: float = 0.0) -> RoadSpot:
	const WIDEST_HALF: float = 14.0
	const SPECK: float = 0.05
	var flat: Vector2 = Vector2(place.x, place.z)
	var deepest: float = 0.0
	var result: RoadSpot = null
	for cell: int in _cell_numbers(_cells_of(Rect2(flat, Vector2.ZERO).grow(WIDEST_HALF))):
		for at: int in range(_starts[cell], _starts[cell + 1]):
			var number: int = _items[at]
			if _classes[number] > WorldTypes.LAST_DRIVABLE_CLASS or _geometries[roads[number]] == own:
				continue
			var distance: float = Geometry2D.get_closest_point_to_segment(
				flat, from[number], to[number]
			).distance_to(flat)
			if distance >= _halves[number] + gap:
				continue
			var spot: RoadSpot = spot_on(number, flat)
			# Hinter dem Straßenende ist der Versatz kleiner als der Abstand.
			if absf(spot.offset) < distance - SPECK:
				continue
			var depth: float = spot.half() + gap - distance
			if depth > deepest and absf(spot.at(0.0, 0.0).y - place.y) <= level:
				deepest = depth
				result = spot
	return result
