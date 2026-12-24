class_name PowerLayer
extends TileLayer
## Freileitungen: Gittermasten, Holzmasten und durchhängende Leiterseile, dazu Funkmasten.

const _WIRE_PARTS: int = 10
const _STEEL: Color = Color(0.45, 0.48, 0.47)
const _WOOD: Color = Color(0.32, 0.25, 0.18)
const _INSULATOR: Color = Color(0.3, 0.2, 0.16)
const _TOWER_HEIGHT: float = 31.0
const _POLE_HEIGHT: float = 9.0
## Aufhängepunkte (seitlich, Höhe).
const _TOWER_WIRES: Array[Vector2] = [
	Vector2(-7.0, 18.0), Vector2(-4.2, 18.0), Vector2(4.2, 18.0), Vector2(7.0, 18.0),
	Vector2(-4.8, 24.0), Vector2(4.8, 24.0), Vector2(0.0, 31.0)
]
const _POLE_WIRES: Array[Vector2] = [Vector2(-0.8, 9.1), Vector2(0.0, 9.35), Vector2(0.8, 9.1)]

var _world: WorldData
var _index: WorldIndex
var _materials: WorldMaterials


func _init(world: WorldData, index: WorldIndex, materials: WorldMaterials, p_radius: float) -> void:
	_world = world
	_index = index
	_materials = materials
	radius = p_radius


func build(tile: Vector2i) -> Variant:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var origin: Vector3 = Vector3(corner.x, 0.0, corner.y)
	var solid: SurfaceBuilder = SurfaceBuilder.new()
	var wires: SurfaceBuilder = SurfaceBuilder.new()
	for entry: Array in WorldIndex.items(_index.lines, tile):
		var line: LinearFeature = entry[0]
		var step: int = entry[1]
		if line.kind not in [WorldTypes.LineKind.POWER_MAJOR, WorldTypes.LineKind.POWER_MINOR]:
			continue
		var major: bool = line.kind == WorldTypes.LineKind.POWER_MAJOR
		_add_mast(solid, line, step, major, origin)
		if step == line.points.size() - 2:
			_add_mast(solid, line, step + 1, major, origin)
		_add_wires(wires, line, step, major, origin)
	for point: WorldPoint in WorldIndex.items(_index.points, tile):
		if point.kind == WorldTypes.PointKind.RADIO_MAST:
			var place: Vector2 = Vector2(point.position.x, point.position.z)
			var foot: Vector3 = Vector3(place.x, _world.height_at(place), place.y)
			RadioMast.add(solid, foot - origin, hash(place))
	if solid.is_empty():
		return null
	var mesh: ArrayMesh = ArrayMesh.new()
	solid.append_to(mesh, _materials.paint)
	wires.append_to(mesh, _materials.wire)
	return mesh


func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = data
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node


## Querrichtung am Mast: senkrecht zur Winkelhalbierenden der Leitung.
static func _across(line: LinearFeature, number: int) -> Vector3:
	var last: int = line.points.size() - 1
	var along: Vector3 = line.points[mini(number + 1, last)] - line.points[maxi(number - 1, 0)]
	along.y = 0.0
	return along.cross(Vector3.UP).normalized()


func _foot(line: LinearFeature, number: int) -> Vector3:
	var place: Vector3 = line.points[number]
	return Vector3(place.x, _world.height_at(Vector2(place.x, place.z)), place.z)


func _add_mast(
	solid: SurfaceBuilder, line: LinearFeature, number: int, major: bool, origin: Vector3
) -> void:
	var foot: Vector3 = _foot(line, number) - origin
	var side: Vector3 = _across(line, number)
	if major:
		_add_tower(solid, foot, side)
		return
	solid.add_tube(foot + Vector3.DOWN * 0.5, foot + Vector3.UP * _POLE_HEIGHT, 0.15, 0.1, 8, _WOOD)
	solid.add_tube(
		foot + Vector3.UP * 8.85 - side * 0.95, foot + Vector3.UP * 8.85 + side * 0.95, 0.05, 0.05, 4, _WOOD
	)
	for wire: Vector2 in _POLE_WIRES:
		var hook: Vector3 = foot + side * wire.x + Vector3.UP * wire.y
		solid.add_tube(hook + Vector3.DOWN * 0.22, hook, 0.05, 0.035, 6, _INSULATOR)


## Gittermast mit vier Eckstielen, Kreuzverbänden und zwei Traversen.
func _add_tower(solid: SurfaceBuilder, foot: Vector3, side: Vector3) -> void:
	const PANELS: int = 8
	var front: Vector3 = side.cross(Vector3.UP)
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var levels: Array[PackedVector3Array] = []
	for level: int in PANELS + 1:
		var share: float = level / float(PANELS)
		var half: float = lerpf(2.6, 0.45, pow(share, 0.72))
		var ring: PackedVector3Array = []
		for corner: Vector2 in corners:
			ring.append(
				foot + (side * corner.x + front * corner.y) * half
				+ Vector3.UP * (share * (_TOWER_HEIGHT - 2.0) - (0.4 if level == 0 else 0.0))
			)
		levels.append(ring)
	for level: int in PANELS:
		for corner: int in 4:
			var next: int = (corner + 1) % 4
			solid.add_tube(levels[level][corner], levels[level + 1][corner], 0.075, 0.065, 4, _STEEL)
			solid.add_tube(levels[level][corner], levels[level + 1][next], 0.032, 0.032, 3, _STEEL)
			solid.add_tube(levels[level][next], levels[level + 1][corner], 0.032, 0.032, 3, _STEEL)
			solid.add_tube(levels[level + 1][corner], levels[level + 1][next], 0.035, 0.035, 3, _STEEL)
	var tip: Vector3 = foot + Vector3.UP * _TOWER_HEIGHT
	for corner: int in 4:
		solid.add_tube(levels[PANELS][corner], tip, 0.05, 0.03, 4, _STEEL)
	for arm: Vector2 in [Vector2(7.2, 20.0), Vector2(5.0, 26.0)] as Array[Vector2]:
		for direction: float in [-1.0, 1.0] as Array[float]:
			var end: Vector3 = foot + side * arm.x * direction + Vector3.UP * arm.y
			for edge: float in [-0.6, 0.6] as Array[float]:
				var root: Vector3 = foot + side * 0.6 * direction + front * edge
				solid.add_tube(root + Vector3.UP * arm.y, end, 0.05, 0.04, 4, _STEEL)
				solid.add_tube(root + Vector3.UP * (arm.y + 1.5), end, 0.045, 0.035, 4, _STEEL)
	for wire: Vector2 in _TOWER_WIRES:
		if wire.x != 0.0:
			var hook: Vector3 = foot + side * wire.x + Vector3.UP * wire.y
			solid.add_tube(hook + Vector3.UP * 2.0, hook, 0.09, 0.09, 6, _INSULATOR)


func _add_wires(
	wires: SurfaceBuilder, line: LinearFeature, step: int, major: bool, origin: Vector3
) -> void:
	var from: Vector3 = _foot(line, step) - origin
	var to: Vector3 = _foot(line, step + 1) - origin
	var side_from: Vector3 = _across(line, step)
	var side_to: Vector3 = _across(line, step + 1)
	var sag: float = from.distance_to(to) * (0.028 if major else 0.016)
	for wire: Vector2 in _TOWER_WIRES if major else _POLE_WIRES:
		var a: Vector3 = from + side_from * wire.x + Vector3.UP * wire.y
		var b: Vector3 = to + side_to * wire.x + Vector3.UP * wire.y
		_add_wire(wires, a, b, sag)


## Band aus zwei Eckpunkten je Stützstelle; der Shader stellt es zur Kamera und
## hält es mindestens knapp einen Pixel breit. NORMAL = Leitungsrichtung.
static func _add_wire(wires: SurfaceBuilder, a: Vector3, b: Vector3, sag: float) -> void:
	var first: int = wires.vertices.size()
	var direction: Vector3 = (b - a).normalized()
	for part: int in _WIRE_PARTS + 1:
		var share: float = part / float(_WIRE_PARTS)
		var place: Vector3 = a.lerp(b, share) + Vector3.DOWN * sag * 4.0 * share * (1.0 - share)
		for edge: float in [-1.0, 1.0] as Array[float]:
			wires.add_vertex(place, direction, Vector2(edge, share))
	for part: int in _WIRE_PARTS:
		var index: int = first + part * 2
		wires.add_triangle(index, index + 1, index + 3)
		wires.add_triangle(index, index + 3, index + 2)
