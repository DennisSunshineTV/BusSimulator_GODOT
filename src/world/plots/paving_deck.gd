class_name PavingDeck
extends RefCounted
## Oberfläche einer befestigten Fläche als Raster, das dem Boden folgt.

## Höhe der Decke über dem Boden.
const LIFT: float = 0.035
const _STEP: float = 1.1
## Auf dieser Länge gleicht eine Zufahrt den Absatz hinter dem Gehweg aus.
const _RAMP: float = 3.4

## Zeilen von vorn nach hinten in Weltkoordinaten.
var grid: Array[PackedVector3Array] = []
var width: float
var length: float


static func create(patch: Plot.Patch, ground: GroundLevel) -> PavingDeck:
	var deck: PavingDeck = PavingDeck.new()
	var c: PackedVector2Array = patch.corners
	deck.length = maxf(c[0].distance_to(c[3]), c[1].distance_to(c[2]))
	deck.width = maxf(c[0].distance_to(c[1]), c[3].distance_to(c[2]))
	var rows: int = maxi(1, ceili(deck.length / _STEP))
	var columns: int = maxi(1, ceili(deck.width / 1.7))
	for row: int in rows + 1:
		var line: PackedVector3Array = []
		for column: int in columns + 1:
			var v: float = row / float(rows)
			var u: float = column / float(columns)
			var place: Vector2 = c[0].lerp(c[1], u).lerp(c[3].lerp(c[2], u), v)
			line.append(ground.at(place) + Vector3.UP * LIFT)
		deck.grid.append(line)
	if patch.is_entry:
		deck._smooth_ramp()
	elif patch.is_level:
		deck._level()
	return deck


## Vom Gehweg führt eine gerade Rampe ins Gelände, statt der Böschung zu folgen.
func _smooth_ramp() -> void:
	var rows: int = grid.size() - 1
	var last: int = clampi(ceili(_RAMP / length * rows), 1, rows)
	for column: int in grid[0].size():
		var start: float = grid[0][column].y - LIFT + 0.005
		var end: float = grid[last][column].y
		for row: int in last:
			var ramp: float = lerpf(start, end, row / float(last))
			grid[row][column].y = ramp if row == 0 else maxf(grid[row][column].y, ramp)


func _level() -> void:
	var top: float = -INF
	for line: PackedVector3Array in grid:
		for point: Vector3 in line:
			top = maxf(top, point.y)
	for line: int in grid.size():
		for column: int in grid[line].size():
			grid[line][column].y = top + 0.03


## Höhe der Decke oder -INF neben der Fläche.
func height_at(place: Vector2) -> float:
	for row: int in grid.size() - 1:
		for column: int in grid[row].size() - 1:
			var a: Vector3 = grid[row][column]
			var b: Vector3 = grid[row][column + 1]
			var c: Vector3 = grid[row + 1][column + 1]
			var d: Vector3 = grid[row + 1][column]
			for triangle: PackedVector3Array in [
				PackedVector3Array([a, b, c]), PackedVector3Array([a, c, d])
			] as Array[PackedVector3Array]:
				var height: float = _height_in(triangle, place)
				if not is_nan(height):
					return height
	return -INF


static func _height_in(corners: PackedVector3Array, place: Vector2) -> float:
	const MARGIN: float = -0.02
	var a: Vector2 = Vector2(corners[0].x, corners[0].z)
	var b: Vector2 = Vector2(corners[1].x, corners[1].z) - a
	var c: Vector2 = Vector2(corners[2].x, corners[2].z) - a
	var area: float = b.cross(c)
	if absf(area) < 0.000001:
		return NAN
	var u: float = (place - a).cross(c) / area
	var v: float = b.cross(place - a) / area
	if u < MARGIN or v < MARGIN or u + v > 1.0 - MARGIN:
		return NAN
	return corners[0].y + u * (corners[1].y - corners[0].y) + v * (corners[2].y - corners[0].y)
