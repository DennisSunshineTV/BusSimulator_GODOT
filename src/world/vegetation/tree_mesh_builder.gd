class_name TreeMeshBuilder
extends RefCounted
## Baut aus einem [TreeSkeleton] Holz und Laubkarten einer Detailstufe.
##
## Vertexfarben: r = Blattflattern, g = Schwingung, b = Kronenlicht, a = Zufallswert der Karte.

enum Detail { FULL, REDUCED }

## In der mittleren Stufe ersetzt eine größere Karte so viele kleine.
const _MERGED: int = 4
const _MERGED_SCALE: float = 1.75
## Vergrößerte Karten wachsen überwiegend nach innen, damit der Umriss der Krone bleibt;
## bei Sträuchern ganz, dort ist eine Karte fast so groß wie die Pflanze.
const _MERGED_INSET: float = 0.7
const _SHRUB_INSET: float = 1.1

var wood: SurfaceBuilder = SurfaceBuilder.new()
var leaves: SurfaceBuilder = SurfaceBuilder.new()

var _species: TreeSpecies
var _skeleton: TreeSkeleton


static func create(
	species: TreeSpecies, skeleton: TreeSkeleton, detail: Detail
) -> TreeMeshBuilder:
	var builder: TreeMeshBuilder = TreeMeshBuilder.new()
	builder._species = species
	builder._skeleton = skeleton
	if detail == Detail.FULL:
		builder._build_full()
	else:
		builder._build_reduced()
	return builder


func _build_full() -> void:
	var is_conifer: bool = _species.habit == TreeSpecies.Habit.CONIFER
	var sides: PackedInt32Array = [12, 3 if is_conifer else 6, 4]
	for axis: TreeSkeleton.Axis in _skeleton.axes:
		_add_tube(axis, sides[axis.order], 1)
	for spray: TreeSkeleton.Spray in _skeleton.sprays:
		_add_card(spray, spray.size, 0.0, 2)


func _build_reduced() -> void:
	for axis: TreeSkeleton.Axis in _skeleton.axes:
		if axis.order == 0:
			_add_tube(axis, 6, 2)
		elif axis.order == 1 and _species.habit == TreeSpecies.Habit.BROADLEAF:
			_add_tube(axis, 3, 2)
	var is_tree: bool = _species.habit in [TreeSpecies.Habit.BROADLEAF, TreeSpecies.Habit.CONIFER]
	var inset_share: float = _MERGED_INSET if is_tree else _SHRUB_INSET
	for index: int in range(0, _skeleton.sprays.size(), _MERGED):
		var spray: TreeSkeleton.Spray = _skeleton.sprays[index]
		var inset: float = spray.size * (_MERGED_SCALE - 1.0) * inset_share
		_add_card(spray, spray.size * _MERGED_SCALE, inset, 1)


## Karte vom Ansatz nach außen, in [param rows] Stücken nach unten gebogen. Sie beginnt
## [param inset] Meter vor dem Ansatz.
func _add_card(spray: TreeSkeleton.Spray, size: float, inset: float, rows: int) -> void:
	var root: Vector3 = spray.at - spray.heading * inset
	var across: Vector3 = spray.heading.cross(spray.face).normalized() * size * 0.5
	var outward: Vector3 = _skeleton.outward_at(root + spray.heading * size * 0.5)
	var front: Vector3 = across.cross(spray.heading).normalized()
	if front.dot(outward) < 0.0:
		front = -front
	# Nachbarkarten sollen ähnlich hell sein, deshalb zählt vor allem die Lage in der Krone.
	var normal: Vector3 = (outward + front * 0.12 + Vector3.UP * 0.3).normalized()
	var sag: float = size * 0.12
	var first: int = leaves.vertices.size()
	for row: int in rows + 1:
		var share: float = row / float(rows)
		var middle: Vector3 = root + spray.heading * size * share + Vector3.DOWN * sag * share * share
		var color: Color = Color(
			0.25 + 0.75 * share, clampf(middle.y / _species.height, 0.0, 1.0),
			lerpf(spray.light * 0.75, spray.light, share), spray.chance
		)
		for side: float in [-1.0, 1.0] as Array[float]:
			leaves.add_vertex(
				middle + across * side, (normal + across.normalized() * side * 0.25).normalized(),
				Vector2(0.5 + side * 0.5, 1.0 - share), color
			)
	for row: int in rows:
		var corner: int = first + row * 2
		leaves.add_triangle(corner, corner + 2, corner + 3)
		leaves.add_triangle(corner, corner + 3, corner + 1)


## Astrohr; [param stride] überspringt Zwischenpunkte.
func _add_tube(axis: TreeSkeleton.Axis, sides: int, stride: int) -> void:
	var path: PackedVector3Array = []
	for index: int in range(0, axis.points.size(), stride):
		path.append(axis.points[index])
	if (axis.points.size() - 1) % stride != 0:
		path.append(axis.points[-1])
	var is_trunk: bool = axis.order == 0
	if is_trunk and path[0].is_zero_approx():
		# Zusätzliche Ringe für den Wurzelanlauf; der Fuß steckt im Boden.
		var next: Vector3 = path[1]
		path[0] = Vector3.DOWN * 0.3
		path.insert(1, next * (0.22 / next.y))
		path.insert(2, next * (0.8 / next.y))
	var rings: int = path.size()
	var turns: float = maxf(1.0, roundf(TAU * axis.from_radius))
	var first: int = wood.vertices.size()
	var along: float = 0.0
	var u: Vector3 = Vector3.RIGHT if absf((path[1] - path[0]).normalized().x) < 0.9 else Vector3.BACK
	for ring: int in rings:
		var direction: Vector3 = (path[mini(ring + 1, rings - 1)] - path[maxi(ring - 1, 0)]).normalized()
		# Das Bezugssystem wandert mit, damit die Rinde sich nicht verdreht.
		u = (u - direction * u.dot(direction)).normalized()
		var v: Vector3 = direction.cross(u)
		if ring > 0:
			along += path[ring].distance_to(path[ring - 1])
		var height: float = path[ring].y
		var radius: float = lerpf(axis.from_radius, axis.to_radius, ring / float(rings - 1))
		for side: int in sides + 1:
			var angle: float = TAU * side / sides
			var normal: Vector3 = u * cos(angle) + v * sin(angle)
			var here: float = radius
			if is_trunk and height < 1.0:
				var foot: float = clampf(1.0 - height / 0.9, 0.0, 1.0)
				here *= 1.0 + foot * foot * (0.55 + 0.3 * sin(angle * 5.0 + 1.3))
			wood.add_vertex(
				path[ring] + normal * here, normal, Vector2(turns * side / sides, along),
				Color(
					0.0, clampf(height / _species.height, 0.0, 1.0),
					0.95 if is_trunk and height < _species.height * _species.crown_start
					else lerpf(0.35, 1.0, _skeleton.light_at(path[ring])), 0.0
				)
			)
	for ring: int in rings - 1:
		for side: int in sides:
			var a: int = first + ring * (sides + 1) + side
			var b: int = a + sides + 1
			wood.add_triangle(a, b, b + 1)
			wood.add_triangle(a, b + 1, a + 1)
