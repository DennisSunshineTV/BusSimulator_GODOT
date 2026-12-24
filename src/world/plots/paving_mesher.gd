class_name PavingMesher
extends RefCounted
## Legt Zufahrten, Wege, Terrassen und Beete als eigene Decke auf das Gelände.

const _KERB: float = 0.07
const _SKIRT: float = 0.45

var _canvas: PlotCanvas
var _ground: GroundLevel


func _init(canvas: PlotCanvas, ground: GroundLevel) -> void:
	_canvas = canvas
	_ground = ground


func add(patch: Plot.Patch) -> void:
	var deck: PavingDeck = PavingDeck.create(patch, _ground)
	var grid: Array[PackedVector3Array] = deck.grid
	_add_surface(_canvas.paving[patch.paving], grid, deck.width, deck.length)
	if patch.paving == Plot.Paving.BED:
		return
	var left: PackedVector3Array = []
	var right: PackedVector3Array = []
	for line: PackedVector3Array in grid:
		left.append(line[0])
		right.append(line[-1])
	var back: PackedVector3Array = grid[-1].duplicate()
	right.reverse()
	back.reverse()
	_add_kerb(left)
	_add_kerb(right)
	if not patch.is_entry:
		_add_kerb(grid[0])
		_add_kerb(back)


func _add_surface(
	target: SurfaceBuilder, grid: Array[PackedVector3Array], width: float, length: float
) -> void:
	var rows: int = grid.size() - 1
	var columns: int = grid[0].size() - 1
	var first: int = target.vertices.size()
	for row: int in rows + 1:
		for column: int in columns + 1:
			var ahead: Vector3 = grid[mini(row + 1, rows)][column] - grid[maxi(row - 1, 0)][column]
			var across: Vector3 = grid[row][mini(column + 1, columns)] - grid[row][maxi(column - 1, 0)]
			var normal: Vector3 = across.cross(ahead).normalized()
			if normal.y < 0.0:
				normal = -normal
			target.add_vertex(
				grid[row][column] - _canvas.origin, normal,
				Vector2(column * width / columns, row * length / rows)
			)
	var is_clockwise: bool = (
		(grid[0][columns] - grid[0][0]).cross(grid[rows][0] - grid[0][0]).y > 0.0
	)
	for row: int in rows:
		for column: int in columns:
			var at: int = first + row * (columns + 1) + column
			if is_clockwise:
				target.add_triangle(at, at + columns + 2, at + 1)
				target.add_triangle(at, at + columns + 1, at + columns + 2)
			else:
				target.add_triangle(at, at + 1, at + columns + 2)
				target.add_triangle(at, at + columns + 2, at + columns + 1)


## Randstein mit Schürze bis ins Erdreich; schließt Lücken zum unebenen Gelände.
func _add_kerb(line: PackedVector3Array) -> void:
	var target: SurfaceBuilder = _canvas.paving[Plot.Paving.CONCRETE]
	var run: float = 0.0
	for step: int in line.size() - 1:
		var a: Vector3 = line[step] - _canvas.origin
		var b: Vector3 = line[step + 1] - _canvas.origin
		var length: float = a.distance_to(b)
		var out: Vector3 = Vector3(b.z - a.z, 0.0, a.x - b.x).normalized() * _KERB
		var top: Vector3 = Vector3.UP * 0.012
		_add_strip(target, a + top, b + top, out, Vector3.ZERO, Rect2(run, 0.0, length, _KERB))
		_add_strip(
			target, a + out + top, b + out + top, Vector3.ZERO, Vector3.DOWN * _SKIRT,
			Rect2(run, 0.0, length, _SKIRT)
		)
		run += length


static func _add_strip(
	target: SurfaceBuilder, a: Vector3, b: Vector3, out: Vector3, down: Vector3, uv: Rect2
) -> void:
	target.add_quad(a, b, b + out + down, a + out + down, uv)
