class_name PropLayer
extends TileLayer
## Straßenausstattung: Laternen, Schilder, Haltestellen, Bänke, Leitpfosten,
## Schutzplanken, Fußgängerüberwege, Sperren, Zäune und Mauern.


class Content:
	extends RefCounted
	var mesh: TileMesh = TileMesh.new()
	var labels: Array[LabelSpec] = []
	var lamps: PackedVector3Array = []
	var shelter_lamps: PackedVector3Array = []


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
	## Leuchten der Wartehallen.
	var shelter_lamps: PackedVector3Array = []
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

	## Markierungsstreifen dicht über der Fahrbahn.
	func add_stripe(from: Vector3, to: Vector3, width: float) -> void:
		var direction: Vector3 = (to - from).normalized()
		var side: Vector3 = direction.cross(Vector3.UP).normalized() * width * 0.5
		var lift: Vector3 = Vector3.UP * 0.012 - origin
		markings.add_quad(
			to - side + lift, to + side + lift, from + side + lift, from - side + lift,
			Rect2(0.0, 0.0, 1.0, 1.0), MARKING
		)

	## Trägt für neue Mauerteile den Baustoff nach.
	func finish_stone(layer: BuildingStyle.Layer) -> void:
		while stone.custom.size() < stone.vertices.size() * 4:
			stone.add_custom(Vector4(layer, 0.3, 100.0, -100.0))

	func obstacle_faces() -> PackedVector3Array:
		var result: PackedVector3Array = paint.faces()
		for builder: SurfaceBuilder in [metal, glass, stone] as Array[SurfaceBuilder]:
			result.append_array(builder.faces())
		return result


const _WHITE: Color = Color(0.86, 0.86, 0.84)
const _BLACK: Color = Color(0.05, 0.05, 0.05)
const _LAMP_GRAY: Color = Color(0.42, 0.46, 0.45)
const _LAMP_HEIGHT: float = 5.2
const _TIMBER: Color = Color(0.42, 0.29, 0.17)
const MARKING: Color = Color(0.8, 0.8, 0.77)
const _DELINEATOR_SPACING: float = 50.0

var _world: WorldData
var _index: WorldIndex
var _materials: WorldMaterials
var _lamp_lights: LampLights
var _shelter_lights: LampLights


## [param lamp_lights] beleuchtet die Laternen und [param shelter_lights] die Wartehallen; für die
## Kollision entfallen sie.
func _init(
	world: WorldData, index: WorldIndex, materials: WorldMaterials, p_radius: float,
	lamp_lights: LampLights = null, shelter_lights: LampLights = null
) -> void:
	_lamp_lights = lamp_lights
	_shelter_lights = shelter_lights
	_world = world
	_index = index
	_materials = materials
	radius = p_radius


## Bauteile einer Kachel ohne Mesh, auch für die Kollision.
func build_site(tile: Vector2i) -> Site:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var site: Site = Site.new(Vector3(corner.x, 0.0, corner.y))
	_add_points(site, tile)
	for platform: StopPlatform in WorldIndex.items(_index.platforms, tile):
		StopMesher.new(site, platform, _world).build()
	for part: Vector3i in WorldIndex.items(_index.roads, tile):
		_add_roadside(site, _index.geometries[part.x], part.y, part.z)
		LaneArrows.new(site, _index.geometries[part.x]).add(part.y, part.z)
	for entry: Array in WorldIndex.items(_index.lines, tile):
		var line: LinearFeature = entry[0]
		var step: int = entry[1]
		_add_boundary(site, line, step)
	return site


func build(tile: Vector2i) -> Variant:
	var site: Site = build_site(tile)
	var content: Content = Content.new()
	content.mesh.add_raised(site.paint, _materials.paint)
	content.mesh.add_raised(site.metal, _materials.metal)
	content.mesh.add_raised(site.stone, _materials.facade)
	content.mesh.add_flat(site.markings, _materials.paint)
	content.mesh.add_flat(site.glass, _materials.glass)
	content.mesh.add_flat(site.lens, _materials.lamp_lens)
	content.lamps = site.lamps
	content.shelter_lamps = site.shelter_lamps
	content.labels = site.signs.labels
	return content if not content.mesh.is_empty() else null


func instantiate(data: Variant) -> Node3D:
	var content: Content = data
	var node: Node3D = content.mesh.instantiate()
	for spec: LabelSpec in content.labels:
		var label: Label3D = spec.instantiate()
		node.add_child(label)
	if _lamp_lights != null:
		_lamp_lights.add_group(node, content.lamps)
	if _shelter_lights != null:
		_shelter_lights.add_group(node, content.shelter_lamps)
	return node


## Standhöhe auf Gehweg, Fahrbahn oder Gelände.
func _foot(place: Vector3) -> Vector3:
	return Vector3(place.x, _index.standing_height(Vector2(place.x, place.z)), place.z)


func _add_points(site: Site, tile: Vector2i) -> void:
	var last_name_place: Vector3 = Vector3.INF
	for point: WorldPoint in WorldIndex.items(_index.points, tile):
		match point.kind:
			WorldTypes.PointKind.LAMP:
				_add_lamp(site, _foot(point.position), point.facing)
			WorldTypes.PointKind.BENCH:
				_add_bench(site, _foot(point.position), point.facing)
			WorldTypes.PointKind.CROSSING:
				if point.text in ["uncontrolled", "zebra", "marked"]:
					_add_zebra(site, point)
			WorldTypes.PointKind.CLOSURE:
				var spot: RoadSpot = _index.road_spot(Vector2(point.position.x, point.position.z), 1.0)
				if spot != null:
					ClosureMesher.new(site, spot, point.facing).build()
			WorldTypes.PointKind.GIVE_WAY, WorldTypes.PointKind.STOP_SIGN, \
			WorldTypes.PointKind.PRIORITY, WorldTypes.PointKind.SPEED_LIMIT, \
			WorldTypes.PointKind.SPEED_END, WorldTypes.PointKind.CITY_LIMIT, \
			WorldTypes.PointKind.STREET_NAME:
				var stacked: bool = point.position.is_equal_approx(last_name_place)
				site.signs.add(point, _foot(point.position), stacked)
				if point.kind == WorldTypes.PointKind.STREET_NAME:
					last_name_place = point.position


## Wo der Kopf einer Laterne sitzt, deren Mast bei [param foot] steht.
static func lamp_head(foot: Vector3, facing: Vector2) -> Vector3:
	return foot + Vector3(facing.x, 0.0, facing.y) * 0.67 + Vector3.UP * (_LAMP_HEIGHT + 0.16)


func _add_lamp(site: Site, foot: Vector3, facing: Vector2) -> void:
	var out: Vector3 = Vector3(facing.x, 0.0, facing.y)
	var side: Vector3 = Vector3.UP.cross(out)
	var base: Vector3 = foot - site.origin
	var top: Vector3 = base + Vector3.UP * _LAMP_HEIGHT
	site.paint.add_tube(base, base + Vector3.UP * 1.1, 0.075, 0.07, 8, _LAMP_GRAY)
	site.paint.add_tube(base + Vector3.UP * 1.1, top, 0.055, 0.04, 8, _LAMP_GRAY)
	var elbow: Vector3 = top + out * 0.35 + Vector3.UP * 0.16
	site.paint.add_tube(top, elbow, 0.036, 0.032, 6, _LAMP_GRAY)
	var head: Vector3 = lamp_head(foot, facing)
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


func _add_zebra(site: Site, point: WorldPoint) -> void:
	var spot: RoadSpot = _index.road_spot(Vector2(point.position.x, point.position.z), 9.0)
	if spot == null:
		return
	var width: float = spot.half() * 2.0
	var count: int = floori(width)
	for stripe: int in count:
		var side: float = (stripe - (count - 1) * 0.5) * 1.0
		site.add_stripe(spot.at(-2.0, side), spot.at(2.0, side), 0.5)
	for side: float in [-1.0, 1.0] as Array[float]:
		var place: Vector3 = spot.at(-side * 2.6, side * (width * 0.5 + 1.05))
		site.signs.add_crossing_sign(_foot(place), -spot.heading() * side)


func _add_roadside(site: Site, geometry: RoadGeometry, from: int, to: int) -> void:
	if not GuardRail.is_rural(geometry.segment):
		return
	var rail: GuardRail = GuardRail.new(geometry, _world, _index)
	var start: float = geometry.distances[from]
	var end: float = geometry.distances[to]
	for side: float in [-1.0, 1.0] as Array[float]:
		var next: float = (floorf(start / _DELINEATOR_SPACING) + 0.5) * _DELINEATOR_SPACING
		while next < end:
			if next >= start and not geometry.segment.bridge and not rail.is_paved_beside(next, side):
				_add_delineator(site, geometry, next, side)
			next += _DELINEATOR_SPACING
	rail.add(site.metal, site.origin, from, to)


## Leitpfosten (Zeichen 620): links zwei runde, rechts ein eckiger Rückstrahler.
func _add_delineator(site: Site, geometry: RoadGeometry, distance: float, side: float) -> void:
	var place: Vector3 = geometry.sample(distance, side * (geometry.half_at(distance) + 0.75))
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
	site.finish_stone(BuildingStyle.Layer.STONE)


func _on_ground(place: Vector3) -> Vector3:
	return Vector3(place.x, _world.height_at(Vector2(place.x, place.z)), place.z)
