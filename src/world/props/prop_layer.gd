class_name PropLayer
extends TileLayer
## Straßenausstattung: Laternen, Schilder, Haltestellen, Bänke, Leitpfosten,
## Schutzplanken, Fußgängerüberwege, Zäune und Mauern.


class Content:
	extends RefCounted
	var mesh: ArrayMesh = ArrayMesh.new()
	var labels: Array[LabelSpec] = []
	var lamps: PackedVector3Array = []


## Zwischenstand einer Kachel.
class Site:
	extends RefCounted
	var origin: Vector3
	var paint: SurfaceBuilder = SurfaceBuilder.new()
	var metal: SurfaceBuilder = SurfaceBuilder.new()
	var glass: SurfaceBuilder = SurfaceBuilder.new()
	var stone: SurfaceBuilder = SurfaceBuilder.new()
	var lens: SurfaceBuilder = SurfaceBuilder.new()
	## Lampenköpfe in Weltkoordinaten.
	var lamps: PackedVector3Array = []
	## Fahrbahnmarkierungen; sie sind kein Hindernis.
	var markings: SurfaceBuilder = SurfaceBuilder.new()
	var signs: SignMesher

	func _init(p_origin: Vector3) -> void:
		origin = p_origin
		signs = SignMesher.new(origin, paint, metal)

	func box(
		target: SurfaceBuilder, center: Vector3, basis: Basis, color: Color = Color.WHITE
	) -> void:
		target.add_box(center - origin, basis, color)

	func obstacle_faces() -> PackedVector3Array:
		var result: PackedVector3Array = paint.faces()
		for builder: SurfaceBuilder in [metal, glass, stone] as Array[SurfaceBuilder]:
			result.append_array(builder.faces())
		return result


const _WHITE: Color = Color(0.86, 0.86, 0.84)
const _BLACK: Color = Color(0.05, 0.05, 0.05)
const _LAMP_GRAY: Color = Color(0.42, 0.46, 0.45)
const _TIMBER: Color = Color(0.42, 0.29, 0.17)
const _SLAB: Color = Color(0.4, 0.4, 0.38)
const _MARKING: Color = Color(0.8, 0.8, 0.77)
const _DELINEATOR_SPACING: float = 50.0
const _RAIL_POST_SPACING: float = 4.0

var _world: WorldData
var _index: WorldIndex
var _materials: WorldMaterials
var _lamp_lights: LampLights


## [param lamp_lights] beleuchtet die Laternen; für die Kollision entfällt es.
func _init(
	world: WorldData, index: WorldIndex, materials: WorldMaterials, p_radius: float,
	lamp_lights: LampLights = null
) -> void:
	_lamp_lights = lamp_lights
	_world = world
	_index = index
	_materials = materials
	radius = p_radius


## Bauteile einer Kachel ohne Mesh, auch für die Kollision.
func build_site(tile: Vector2i) -> Site:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var site: Site = Site.new(Vector3(corner.x, 0.0, corner.y))
	_add_points(site, tile)
	for stop: BusStop in WorldIndex.items(_index.bus_stops, tile):
		_add_bus_stop(site, stop)
	for part: Vector3i in WorldIndex.items(_index.roads, tile):
		_add_roadside(site, _index.geometries[part.x], part.y, part.z)
	for entry: Array in WorldIndex.items(_index.lines, tile):
		var line: LinearFeature = entry[0]
		var step: int = entry[1]
		_add_boundary(site, line, step)
	return site


func build(tile: Vector2i) -> Variant:
	var site: Site = build_site(tile)
	var content: Content = Content.new()
	site.paint.append_to(content.mesh, _materials.paint)
	site.markings.append_to(content.mesh, _materials.paint)
	site.metal.append_to(content.mesh, _materials.metal)
	site.glass.append_to(content.mesh, _materials.glass)
	site.lens.append_to(content.mesh, _materials.lamp_lens)
	content.lamps = site.lamps
	site.stone.append_to(content.mesh, _materials.facade)
	content.labels = site.signs.labels
	return content if content.mesh.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	var content: Content = data
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = content.mesh
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for spec: LabelSpec in content.labels:
		var label: Label3D = spec.instantiate()
		node.add_child(label)
	if _lamp_lights != null:
		_lamp_lights.add_group(node, content.lamps)
	return node


## Standhöhe auf Gehweg, Fahrbahn oder Gelände.
func _foot(place: Vector3) -> Vector3:
	var flat: Vector2 = Vector2(place.x, place.z)
	var spot: RoadSpot = _index.road_spot(flat, 9.0)
	if spot != null:
		var height: float = spot.standing_height()
		if not is_nan(height):
			return Vector3(place.x, height, place.z)
	var yard: YardData = _index.yard_at(flat)
	if yard != null:
		var level: GroundLevel = _index.ground_level(WorldStreamer.tile_of(flat))
		return YardDeck.new(_world, level, yard, Rect2(flat, Vector2.ZERO)).at(flat)
	return Vector3(place.x, _world.height_at(flat), place.z)


func _add_points(site: Site, tile: Vector2i) -> void:
	var last_name_place: Vector3 = Vector3.INF
	for point: WorldPoint in WorldIndex.items(_index.points, tile):
		match point.kind:
			WorldTypes.PointKind.LAMP:
				_add_lamp(site, _foot(_clear_of_road(point)), point.facing)
			WorldTypes.PointKind.BENCH:
				_add_bench(site, _foot(point.position), point.facing)
			WorldTypes.PointKind.CROSSING:
				if point.text in ["uncontrolled", "zebra", "marked"]:
					_add_zebra(site, point)
			WorldTypes.PointKind.GIVE_WAY, WorldTypes.PointKind.STOP_SIGN, \
			WorldTypes.PointKind.PRIORITY, WorldTypes.PointKind.SPEED_LIMIT, \
			WorldTypes.PointKind.SPEED_END, WorldTypes.PointKind.CITY_LIMIT, \
			WorldTypes.PointKind.STREET_NAME:
				var stacked: bool = point.position.is_equal_approx(last_name_place)
				site.signs.add(point, _foot(point.position), stacked)
				if point.kind == WorldTypes.PointKind.STREET_NAME:
					last_name_place = point.position


## Rückt Laternen von der Bordsteinkante ab, damit ausschwenkende Busse vorbeikommen.
func _clear_of_road(point: WorldPoint) -> Vector3:
	const SETBACK: float = 0.4
	var place: Vector3 = point.position - Vector3(point.facing.x, 0.0, point.facing.y) * SETBACK
	return point.position if _index.is_inside_building(Vector2(place.x, place.z)) else place


func _add_lamp(site: Site, foot: Vector3, facing: Vector2) -> void:
	const HEIGHT: float = 5.2
	var out: Vector3 = Vector3(facing.x, 0.0, facing.y)
	var side: Vector3 = Vector3.UP.cross(out)
	var base: Vector3 = foot - site.origin
	var top: Vector3 = base + Vector3.UP * HEIGHT
	site.paint.add_tube(base, base + Vector3.UP * 1.1, 0.075, 0.07, 8, _LAMP_GRAY)
	site.paint.add_tube(base + Vector3.UP * 1.1, top, 0.055, 0.04, 8, _LAMP_GRAY)
	var elbow: Vector3 = top + out * 0.35 + Vector3.UP * 0.16
	site.paint.add_tube(top, elbow, 0.036, 0.032, 6, _LAMP_GRAY)
	var head: Vector3 = elbow + out * 0.32 + site.origin
	site.box(site.paint, head, Basis(side * 0.13, Vector3.UP * 0.04, out * 0.33), _LAMP_GRAY)
	site.box(
		site.lens, head + Vector3.DOWN * 0.042, Basis(side * 0.09, Vector3.UP * 0.006, out * 0.25),
		Color.WHITE
	)
	site.lamps.append(head)


func _add_bench(site: Site, foot: Vector3, facing: Vector2) -> void:
	var out: Vector3 = Vector3(facing.x, 0.0, facing.y)
	if out.is_zero_approx():
		out = Vector3.BACK
	var side: Vector3 = Vector3.UP.cross(out)
	for slat: int in 4:
		site.box(
			site.paint, foot + Vector3.UP * 0.46 + out * (slat * 0.115 - 0.17),
			Basis(side * 0.85, Vector3.UP * 0.018, out * 0.048), _TIMBER
		)
	for slat: int in 3:
		site.box(
			site.paint, foot + Vector3.UP * (0.6 + slat * 0.13) - out * (0.25 + slat * 0.035),
			Basis(side * 0.85, Vector3.UP * 0.048, out * 0.018), _TIMBER
		)
	for end: float in [-0.62, 0.62] as Array[float]:
		var base: Vector3 = foot + side * end - site.origin
		site.metal.add_tube(base + out * 0.17, base + out * 0.17 + Vector3.UP * 0.45, 0.022, 0.022, 6)
		site.metal.add_tube(base - out * 0.2, base - out * 0.34 + Vector3.UP * 0.92, 0.022, 0.022, 6)
		site.metal.add_tube(
			base + out * 0.17 + Vector3.UP * 0.44, base - out * 0.27 + Vector3.UP * 0.44, 0.018, 0.018, 6
		)


func _add_bus_stop(site: Site, stop: BusStop) -> void:
	var front: Vector3 = Vector3(stop.facing.x, 0.0, stop.facing.y)
	if front.is_zero_approx():
		return
	var foot: Vector3 = _foot(stop.position)
	site.signs.add_bus_stop(foot, front, stop.name, "  ".join(stop.lines))
	var along: Vector3 = Vector3.UP.cross(front)
	if stop.shelter and _fits_shelter(stop.position, front, along):
		_add_shelter(site, stop.position - front * 2.1 + along * 3.0, front, along)
	elif stop.bench:
		_add_bench(site, _foot(stop.position - front * 0.95 + along * 2.2), stop.facing)
	_add_bin(site, _foot(stop.position - front * 0.3 + along * 0.9))
	_add_stop_marking(site, stop)


func _fits_shelter(place: Vector3, front: Vector3, along: Vector3) -> bool:
	for offset: Vector2 in [
		Vector2(0.9, 1.2), Vector2(0.9, 4.8), Vector2(3.0, 1.2), Vector2(3.0, 4.8)
	] as Array[Vector2]:
		var at: Vector3 = place - front * offset.x + along * offset.y
		if _index.is_inside_building(Vector2(at.x, at.z)):
			return false
	return true


## Glasunterstand mit Stahlrahmen, 3,4 m breit.
func _add_shelter(site: Site, place: Vector3, front: Vector3, along: Vector3) -> void:
	const HALF: float = 1.7
	const DEPTH: float = 0.72
	const HEIGHT: float = 2.35
	var foot: Vector3 = _foot(place)
	var frame: Color = Color(0.16, 0.18, 0.2)
	site.box(
		site.stone, foot + Vector3.DOWN * 0.2, Basis(along * (HALF + 0.15), Vector3.UP * 0.22, front * (DEPTH + 0.15)),
		_SLAB
	)
	_finish_stone(site, BuildingStyle.Layer.CONCRETE)
	for x: float in [-HALF, 0.0, HALF] as Array[float]:
		for z: float in [-DEPTH, DEPTH] as Array[float]:
			if x == 0.0 and z > 0.0:
				continue
			site.box(
				site.paint, foot + along * x + front * z + Vector3.UP * HEIGHT * 0.5,
				Basis(along * 0.03, Vector3.UP * HEIGHT * 0.5, front * 0.03), frame
			)
	site.box(
		site.paint, foot + Vector3.UP * (HEIGHT + 0.05) + front * 0.12,
		Basis(along * (HALF + 0.12), Vector3.UP * 0.05, front * (DEPTH + 0.25)), frame
	)
	for half: float in [-0.5, 0.5] as Array[float]:
		site.box(
			site.glass, foot + along * HALF * half - front * DEPTH + Vector3.UP * 1.25,
			Basis(along * (HALF * 0.5 - 0.05), Vector3.UP * 1.0, front * 0.005)
		)
	for end: float in [-HALF, HALF] as Array[float]:
		site.box(
			site.glass, foot + along * end + Vector3.UP * 1.25,
			Basis(along * 0.005, Vector3.UP * 1.0, front * (DEPTH - 0.05))
		)
	site.box(
		site.paint, foot - front * (DEPTH - 0.3) + Vector3.UP * 0.46,
		Basis(along * (HALF - 0.35), Vector3.UP * 0.025, front * 0.19), _TIMBER
	)
	for leg: float in [-0.9, 0.9] as Array[float]:
		site.box(
			site.paint, foot - front * (DEPTH - 0.3) + along * leg + Vector3.UP * 0.22,
			Basis(along * 0.025, Vector3.UP * 0.22, front * 0.15), frame
		)


func _add_bin(site: Site, foot: Vector3) -> void:
	var base: Vector3 = foot - site.origin
	site.metal.add_tube(base, base + Vector3.UP * 1.05, 0.025, 0.025, 6)
	var body: Vector3 = base + Vector3(0.17, 0.5, 0.0)
	site.paint.add_tube(body, body + Vector3.UP * 0.5, 0.13, 0.16, 10, Color(0.12, 0.27, 0.18))


## Zickzacklinie (Zeichen 299) entlang der Haltestelle.
func _add_stop_marking(site: Site, stop: BusStop) -> void:
	var spot: RoadSpot = _index.road_spot(Vector2(stop.position.x, stop.position.z), 9.0)
	if spot == null or spot.geometry.segment.surface != WorldTypes.Surface.ASPHALT:
		return
	var side: float = signf(spot.offset)
	var half: float = spot.geometry.segment.width * 0.5
	var inner: float = side * (half - 1.35)
	var outer: float = side * (half - 0.2)
	const TEETH: int = 12
	const LENGTH: float = 1.5
	for tooth: int in TEETH:
		var from: float = (tooth - TEETH * 0.5) * LENGTH
		if (
			spot.distance + from < 0.0
			or spot.distance + from + LENGTH > spot.geometry.length()
		):
			continue
		var is_even: bool = tooth % 2 == 0
		_add_stripe(
			site, spot.at(from, inner if is_even else outer),
			spot.at(from + LENGTH, outer if is_even else inner), 0.12
		)


## Markierungsstreifen dicht über der Fahrbahn.
func _add_stripe(site: Site, from: Vector3, to: Vector3, width: float) -> void:
	var direction: Vector3 = (to - from).normalized()
	var side: Vector3 = direction.cross(Vector3.UP).normalized() * width * 0.5
	var lift: Vector3 = Vector3.UP * 0.012 - site.origin
	site.markings.add_quad(
		to - side + lift, to + side + lift, from + side + lift, from - side + lift,
		Rect2(0.0, 0.0, 1.0, 1.0), _MARKING
	)


func _add_zebra(site: Site, point: WorldPoint) -> void:
	var spot: RoadSpot = _index.road_spot(Vector2(point.position.x, point.position.z), 9.0)
	if spot == null:
		return
	var width: float = spot.geometry.segment.width
	var count: int = floori(width)
	for stripe: int in count:
		var side: float = (stripe - (count - 1) * 0.5) * 1.0
		_add_stripe(site, spot.at(-2.0, side), spot.at(2.0, side), 0.5)
	for side: float in [-1.0, 1.0] as Array[float]:
		var place: Vector3 = spot.at(-side * 2.6, side * (width * 0.5 + 0.45))
		site.signs.add_crossing_sign(_foot(place), -spot.heading() * side)


func _add_roadside(site: Site, geometry: RoadGeometry, from: int, to: int) -> void:
	var segment: RoadSegment = geometry.segment
	var is_motorway: bool = segment.road_class == WorldTypes.RoadClass.MOTORWAY
	var is_rural: bool = segment.road_class <= WorldTypes.RoadClass.MINOR and not segment.in_town
	if not is_rural:
		return
	var start: float = geometry.distances[from]
	var end: float = geometry.distances[to]
	for side: float in [-1.0, 1.0] as Array[float]:
		var next: float = (floorf(start / _DELINEATOR_SPACING) + 0.5) * _DELINEATOR_SPACING
		while next < end:
			if next >= start and not segment.bridge:
				_add_delineator(site, geometry, next, side)
			next += _DELINEATOR_SPACING
		if segment.bridge:
			continue
		for step: int in range(from + 1, to + 1):
			var middle: float = (geometry.distances[step - 1] + geometry.distances[step]) * 0.5
			if _needs_rail(geometry, middle, side, is_motorway):
				_add_rail(site, geometry, step, side)


## Leitpfosten (Zeichen 620): links zwei runde, rechts ein eckiger Rückstrahler.
func _add_delineator(site: Site, geometry: RoadGeometry, distance: float, side: float) -> void:
	var place: Vector3 = geometry.sample(distance, side * (geometry.segment.width * 0.5 + 0.75))
	var ahead: Vector3 = (geometry.sample(distance + 1.0, 0.0) - geometry.sample(distance - 1.0, 0.0)).normalized()
	ahead.y = 0.0
	var right: Vector3 = ahead.cross(Vector3.UP).normalized()
	var foot: Vector3 = place + Vector3.DOWN * 0.15
	site.box(
		site.paint, foot + Vector3.UP * 0.42, Basis(right * 0.055, Vector3.UP * 0.42, -ahead * 0.045), _WHITE
	)
	site.box(
		site.paint, foot + Vector3.UP * 0.94, Basis(right * 0.056, Vector3.UP * 0.1, -ahead * 0.046), _BLACK
	)
	site.box(
		site.paint, foot + Vector3.UP * 1.07, Basis(right * 0.055, Vector3.UP * 0.035, -ahead * 0.045), _WHITE
	)
	site.box(
		site.paint, foot + Vector3.UP * 0.94, Basis(right * 0.022, Vector3.UP * 0.075, -ahead * 0.05),
		Color(0.95, 0.94, 0.9)
	)


## Schutzplanken an der Autobahn und wo die Böschung steil abfällt.
func _needs_rail(geometry: RoadGeometry, distance: float, side: float, is_motorway: bool) -> bool:
	if is_motorway and side < 0.0:
		return true
	var half: float = geometry.segment.width * 0.5
	var edge: Vector3 = geometry.sample(distance, side * half)
	var beyond: Vector3 = geometry.sample(distance, side * (half + 7.0))
	return edge.y - _world.height_at(Vector2(beyond.x, beyond.z)) > (1.6 if is_motorway else 2.6)


func _add_rail(site: Site, geometry: RoadGeometry, step: int, side: float) -> void:
	var offset: float = side * (geometry.segment.width * 0.5 + 0.5)
	var from: float = geometry.distances[step - 1]
	var to: float = geometry.distances[step]
	var a: Vector3 = geometry.sample(from, offset) - site.origin
	var b: Vector3 = geometry.sample(to, offset) - site.origin
	var toward: Vector3 = (geometry.sample(from, 0.0) - geometry.sample(from, side)).normalized()
	# Doppelwelle: vier schräge Bahnen übereinander.
	var profile: PackedVector2Array = [
		Vector2(0.0, 0.75), Vector2(0.08, 0.69), Vector2(0.08, 0.63), Vector2(0.01, 0.59),
		Vector2(0.08, 0.55), Vector2(0.08, 0.49), Vector2(0.0, 0.43)
	]
	for strip: int in profile.size() - 1:
		var high: Vector3 = toward * profile[strip].x + Vector3.UP * profile[strip].y
		var low: Vector3 = toward * profile[strip + 1].x + Vector3.UP * profile[strip + 1].y
		site.metal.add_quad(a + high, b + high, b + low, a + low, Rect2(0.0, 0.0, 1.0, 1.0))
		site.metal.add_quad(b + high, a + high, a + low, b + low, Rect2(0.0, 0.0, 1.0, 1.0))
	var next: float = ceilf(from / _RAIL_POST_SPACING) * _RAIL_POST_SPACING
	while next < to:
		var foot: Vector3 = geometry.sample(next, offset) - site.origin
		site.metal.add_tube(
			foot + Vector3.DOWN * 0.7 - toward * 0.05, foot + Vector3.UP * 0.72 - toward * 0.05, 0.05, 0.05, 4
		)
		next += _RAIL_POST_SPACING


func _add_boundary(site: Site, line: LinearFeature, step: int) -> void:
	var a: Vector3 = line.points[step]
	var b: Vector3 = line.points[step + 1]
	var length: float = Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	if length < 0.1:
		return
	if line.kind == WorldTypes.LineKind.FENCE:
		_add_fence(site, a, b, length)
	elif line.kind == WorldTypes.LineKind.WALL:
		_add_wall(site, a, b, length)


func _add_fence(site: Site, a: Vector3, b: Vector3, length: float) -> void:
	var posts: int = maxi(1, roundi(length / 2.5))
	var last: Vector3 = _on_ground(a)
	for post: int in range(1, posts + 1):
		var next: Vector3 = _on_ground(a.lerp(b, post / float(posts)))
		var foot: Vector3 = last - site.origin
		site.paint.add_tube(foot + Vector3.DOWN * 0.2, foot + Vector3.UP * 1.25, 0.045, 0.04, 6, _TIMBER)
		for height: float in [0.45, 0.8, 1.12] as Array[float]:
			var lift: Vector3 = Vector3.UP * height - site.origin
			site.paint.add_tube(last + lift, next + lift, 0.03, 0.03, 4, _TIMBER)
		last = next


func _add_wall(site: Site, a: Vector3, b: Vector3, length: float) -> void:
	const HEIGHT: float = 1.25
	var parts: int = maxi(1, ceili(length / 4.0))
	var side: Vector3 = (b - a).cross(Vector3.UP).normalized() * 0.17
	for part: int in parts:
		var from: Vector3 = _on_ground(a.lerp(b, part / float(parts))) - site.origin
		var to: Vector3 = _on_ground(a.lerp(b, (part + 1) / float(parts))) - site.origin
		var high: Vector3 = Vector3.UP * HEIGHT
		var low: Vector3 = Vector3.DOWN * 0.5
		var along: float = length * part / parts
		var area: Rect2 = Rect2(along, HEIGHT, length / parts, -HEIGHT - 0.5)
		site.stone.add_quad(from + side + high, to + side + high, to + side + low, from + side + low, area)
		site.stone.add_quad(to - side + high, from - side + high, from - side + low, to - side + low, area)
		site.stone.add_quad(
			to - side + high, to + side + high, from + side + high, from - side + high,
			Rect2(along, 0.0, length / parts, 0.34)
		)
	_finish_stone(site, BuildingStyle.Layer.STONE)


func _on_ground(place: Vector3) -> Vector3:
	return Vector3(place.x, _world.height_at(Vector2(place.x, place.z)), place.z)


static func _finish_stone(site: Site, layer: BuildingStyle.Layer) -> void:
	while site.stone.custom.size() < site.stone.vertices.size() * 4:
		site.stone.add_custom(Vector4(layer, 0.3, 100.0, -100.0))
