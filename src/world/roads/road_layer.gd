class_name RoadLayer
extends TileLayer
## Fahrbahnen, Kreuzungen, Bordsteine, Gehwege, Bankette und Brücken.

const KERB_HEIGHT: float = 0.12
const _KERB_WIDTH: float = 0.15
## Ab dieser Gehwegbreite hat der Bordstein seine volle Höhe.
const _FULL_KERB_WIDTH: float = 1.0
## Breite der Brückenkappe und Abstand des Geländers von der Fahrbahn.
const _BRIDGE_EDGE: float = 0.8
const _RAILING_GAP: float = 0.62
const _BRIDGE_DEPTH: float = 0.95
const _RAILING_HEIGHT: float = 1.05
const _POST_SPACING: float = 2.0
const _PIER_SPACING: float = 18.0
const _WIDEST_PIER_SPACING: float = 45.0
## Wege liegen minimal tiefer als Straßen, damit Einmündungen nicht flimmern.
const _CLASS_DROP: float = 0.004
const _NO_YIELD: float = 1000.0
## Breite der Bankette, die in das tiefer liegende Gelände auslaufen.
const ROAD_VERGE: float = 2.8
const _PATH_VERGE: float = 1.3
## So weit neben Fahrbahn oder Gehweg wird nach einem Hof gesucht.
const _YARD_PROBE: float = 0.4

enum _Material { SIDEWALK, CONCRETE, VERGE, METAL }

const _MARKED_CLASSES: Array[WorldTypes.RoadClass] = [
	WorldTypes.RoadClass.MAIN, WorldTypes.RoadClass.MINOR
]


## Baut die Oberflächen einer Kachel in Kachelkoordinaten auf.
class Builder:
	extends RefCounted
	var origin: Vector3
	var roads: Dictionary[WorldTypes.Surface, SurfaceBuilder] = {}
	var parts: Array[SurfaceBuilder] = []
	## Böschungen unter anschließenden Höfen: nicht gezeichnet, geben ihnen aber die Höhe vor.
	var covered: SurfaceBuilder = SurfaceBuilder.new()

	func _init(p_origin: Vector3) -> void:
		origin = p_origin
		for _part: int in _Material.size():
			parts.append(SurfaceBuilder.new())

	func road(surface: WorldTypes.Surface) -> SurfaceBuilder:
		if not roads.has(surface):
			roads[surface] = SurfaceBuilder.new()
		return roads[surface]

	## Befestigte Flächen: Fahrbahnen, Gehwege, Bordsteine und Brückenkappen.
	func paved() -> Array[SurfaceBuilder]:
		var result: Array[SurfaceBuilder] = []
		result.assign(roads.values())
		result.append(parts[_Material.SIDEWALK])
		result.append(parts[_Material.CONCRETE])
		return result

	func verge() -> SurfaceBuilder:
		return parts[_Material.VERGE]

	func walks() -> SurfaceBuilder:
		return parts[_Material.SIDEWALK]

	func railing() -> SurfaceBuilder:
		return parts[_Material.METAL]


var _world: WorldData
var _index: WorldIndex
var _materials: WorldMaterials


func _init(world: WorldData, index: WorldIndex, materials: WorldMaterials, p_radius: float) -> void:
	_world = world
	_index = index
	_materials = materials
	radius = p_radius
	priority_factor = 0.8


## Flächen einer Kachel ohne Mesh, auch für die Kollision.
func build_surfaces(tile: Vector2i) -> Builder:
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var builder: Builder = Builder.new(Vector3(corner.x, 0.0, corner.y))
	for part: Vector3i in WorldIndex.items(_index.roads, tile):
		_build_road(builder, _index.geometries[part.x], part.y, part.z)
	for junction: RoadJunction in WorldIndex.items(_index.junctions, tile):
		_build_junction(builder, junction)
	return builder


func build(tile: Vector2i) -> Variant:
	var builder: Builder = build_surfaces(tile)
	var mesh: ArrayMesh = ArrayMesh.new()
	for surface: WorldTypes.Surface in builder.roads:
		builder.roads[surface].append_to(mesh, _materials.road(surface))
	builder.parts[_Material.SIDEWALK].append_to(mesh, _materials.sidewalk, true)
	builder.parts[_Material.CONCRETE].append_to(mesh, _materials.concrete, true)
	builder.parts[_Material.VERGE].append_to(mesh, _materials.terrain)
	builder.parts[_Material.METAL].append_to(mesh, _materials.metal)
	return mesh if mesh.get_surface_count() > 0 else null


func instantiate(data: Variant) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = data
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	return node


func _build_road(builder: Builder, geometry: RoadGeometry, from: int, to: int) -> void:
	var segment: RoadSegment = geometry.segment
	var half: float = segment.width * 0.5
	var drop: float = -_CLASS_DROP * segment.road_class
	var target: SurfaceBuilder = builder.road(segment.surface)
	var style: float = _marking_style(segment)
	var total: float = geometry.length()
	var first: int = target.vertices.size()
	# Drei Punkte je Querschnitt; die Mitte hält Texturkoordinaten genau.
	for index: int in range(from, to + 1):
		var center: Vector3 = geometry.points[index] - builder.origin + Vector3(0.0, drop, 0.0)
		var along: float = geometry.distances[index]
		var dust: Color = _dust_at(geometry, index)
		for side: float in [-half, 0.0, half] as Array[float]:
			target.add_vertex(
				center + geometry.sides[index] * side, geometry.ups[index], Vector2(side, along), dust
			)
			target.add_custom(Vector4(
				half, style,
				along if segment.yields_at_start else _NO_YIELD,
				total - along if segment.yields_at_end else _NO_YIELD
			))
	for row: int in to - from:
		var near: int = first + row * 3
		for lane: int in 2:
			target.add_triangle(near + 3 + lane, near + 4 + lane, near + 1 + lane)
			target.add_triangle(near + 3 + lane, near + 1 + lane, near + lane)
	if segment.bridge:
		_build_bridge(builder, geometry, from, to)
	else:
		_build_edge(builder, geometry, from, to, 1.0, segment.sidewalk_right)
		_build_edge(builder, geometry, from, to, -1.0, segment.sidewalk_left)


## Randstaub links (r) und rechts (g); wo ein Hof anschließt, wird er weggefahren.
func _dust_at(geometry: RoadGeometry, index: int) -> Color:
	var dust: Color = Color.WHITE
	for side: int in 2:
		var reach: float = (geometry.segment.width * 0.5 + _YARD_PROBE) * (side * 2 - 1)
		if _is_at_yard(geometry.points[index], geometry.sides[index] * reach):
			dust[side] = 0.0
	return dust


func _is_at_yard(point: Vector3, away: Vector3) -> bool:
	return _index.yard_at(Vector2(point.x + away.x, point.z + away.z)) != null


static func _marking_style(segment: RoadSegment) -> float:
	if segment.road_class == WorldTypes.RoadClass.MOTORWAY:
		return 3.0
	if segment.road_class in _MARKED_CLASSES and segment.lanes >= 2 and not segment.oneway:
		return 1.0 if segment.in_town else 2.0
	return 0.0


## Bordstein mit Gehweg oder Bankett auf einer Straßenseite.
func _build_edge(
	builder: Builder, geometry: RoadGeometry, from: int, to: int, side: float, sidewalk: float
) -> void:
	var line: PackedVector3Array = []
	var outward: PackedVector3Array = []
	var widths: PackedFloat32Array = []
	var along: PackedFloat32Array = []
	var joined: PackedByteArray = []
	var half: float = geometry.segment.width * 0.5
	for index: int in range(from, to + 1):
		line.append(geometry.points[index] + geometry.sides[index] * half * side)
		outward.append(geometry.sides[index] * side)
		widths.append(sidewalk)
		along.append(geometry.distances[index])
		joined.append(_is_at_yard(line[-1], outward[-1] * (sidewalk + _YARD_PROBE)))
	_extrude_edge(
		builder, line, outward, widths, along, joined, side < 0.0,
		verge_width(geometry.segment)
	)
	if sidewalk > 0.0:
		if from == 0:
			_build_sidewalk_end(builder, line[0], outward[0], sidewalk, side < 0.0)
		if to == geometry.points.size() - 1:
			_build_sidewalk_end(builder, line[-1], outward[-1], sidewalk, side > 0.0)


## Stirnfläche, falls der Gehweg am Abschnittsende nicht weitergeführt wird.
func _build_sidewalk_end(
	builder: Builder, edge: Vector3, outward: Vector3, width: float, flipped: bool
) -> void:
	var base: Vector3 = edge - builder.origin
	var inner_top: Vector3 = base + Vector3.UP * KERB_HEIGHT
	var outer_top: Vector3 = base + outward * width + Vector3.UP * (KERB_HEIGHT + 0.02 * width)
	var outer_low: Vector3 = base + outward * width + Vector3.DOWN * 0.3
	var inner_low: Vector3 = base + Vector3.DOWN * 0.3
	var area: Rect2 = Rect2(0.0, 0.0, width, 0.42)
	var concrete: SurfaceBuilder = builder.parts[_Material.CONCRETE]
	if flipped:
		concrete.add_quad(outer_top, inner_top, inner_low, outer_low, area)
	else:
		concrete.add_quad(inner_top, outer_top, outer_low, inner_low, area)


static func verge_width(segment: RoadSegment) -> float:
	return ROAD_VERGE if segment.is_drivable() else _PATH_VERGE


## Querschnitt neben der Fahrbahn (Abstand, Höhe). Die letzten Punkte bilden das Bankett:
## zwei hinter einem Gehweg, sonst alle drei.
static func edge_profile(sidewalk: float, has_sidewalk: bool, verge: float) -> PackedVector2Array:
	if not has_sidewalk:
		return [Vector2(-0.06, -0.012), Vector2(verge * 0.4, -0.1), Vector2(verge, -0.75)]
	var outer: float = maxf(sidewalk, _KERB_WIDTH + 0.02)
	# Läuft der Gehweg aus, senkt sich der Bordstein auf Fahrbahnhöhe ab.
	var height: float = KERB_HEIGHT * clampf(sidewalk / _FULL_KERB_WIDTH, 0.0, 1.0)
	return [
		Vector2(0.0, -0.04), Vector2(0.0, height), Vector2(_KERB_WIDTH, height),
		Vector2(outer, height + 0.02 * outer), Vector2(outer + 2.4, -0.55)
	]


## Querschnitt an einem Punkt des Fahrbahnrands. Liegt das Gelände tiefer als das Bankett, reicht
## die Böschung bis dorthin; sonst klaffte darunter eine Lücke.
static func profile_at(
	world: WorldData, point: Vector3, outward: Vector3, sidewalk: float, has_sidewalk: bool,
	verge: float
) -> PackedVector2Array:
	const BELOW_GROUND: float = 0.2
	const DEEPEST: float = -7.0
	var profile: PackedVector2Array = edge_profile(sidewalk, has_sidewalk, verge)
	var foot: Vector3 = point + outward * profile[-1].x
	var ground: float = world.surface_height_at(Vector2(foot.x, foot.z)) - point.y
	profile[-1].y = clampf(ground - BELOW_GROUND, DEEPEST, profile[-1].y)
	return profile


## Gehwegbreiten entlang einer Bordsteinkurve, gleichmäßig von einer Straße zur anderen.
static func corner_widths(corner: PackedVector3Array, sidewalks: Vector2) -> PackedFloat32Array:
	var along: PackedFloat32Array = [0.0]
	for index: int in range(1, corner.size()):
		along.append(along[-1] + corner[index - 1].distance_to(corner[index]))
	var widths: PackedFloat32Array = []
	for distance: float in along:
		widths.append(lerpf(sidewalks.x, sidewalks.y, distance / maxf(along[-1], 0.001)))
	return widths


## Zieht das Randprofil entlang einer Linie. [param mirrored] kehrt den Umlaufsinn
## um, wenn das Straßeninnere rechts der Linie liegt. Wo [param joined] gesetzt ist, schließt ein
## Hof an und die Böschung entfällt.
func _extrude_edge(
	builder: Builder, line: PackedVector3Array, outward: PackedVector3Array,
	widths: PackedFloat32Array, along: PackedFloat32Array, joined: PackedByteArray, mirrored: bool,
	verge: float = ROAD_VERGE
) -> void:
	var has_sidewalk: bool = false
	for width: float in widths:
		has_sidewalk = has_sidewalk or width > 0.0
	var profiles: Array[PackedVector2Array] = []
	for index: int in line.size():
		profiles.append(profile_at(
			_world, line[index], outward[index], widths[index], has_sidewalk, verge
		))
	var kinds: Array[_Material] = [
		_Material.CONCRETE, _Material.CONCRETE, _Material.SIDEWALK, _Material.VERGE
	]
	var gravel: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.0] if has_sidewalk else [1.0, 0.3, 0.0]
	for edge: int in profiles[0].size() - 1:
		var kind: _Material = kinds[edge] if has_sidewalk else _Material.VERGE
		var target: SurfaceBuilder = builder.parts[kind]
		var first: int = target.vertices.size()
		for index: int in line.size():
			var a: Vector2 = profiles[index][edge]
			var b: Vector2 = profiles[index][edge + 1]
			var direction: Vector2 = (b - a).normalized()
			var normal: Vector3 = outward[index] * -direction.y + Vector3.UP * direction.x
			for corner: int in 2:
				var point: Vector2 = a if corner == 0 else b
				var color: Color = Color(gravel[edge + corner], 1.0, 0.0)
				var across: float = point.x + absf(point.y) if edge != 2 else point.x
				target.add_vertex(
					line[index] - builder.origin + outward[index] * point.x + Vector3.UP * point.y,
					normal, Vector2(across, along[index]), color
				)
		for step: int in line.size() - 1:
			var near: int = first + step * 2
			if kind == _Material.VERGE and joined[step] == 1 and joined[step + 1] == 1:
				var a: Array[Vector3] = [target.vertices[near], target.vertices[near + 1]]
				var b: Array[Vector3] = [target.vertices[near + 2], target.vertices[near + 3]]
				builder.covered.add_quad(a[0], a[1], b[1], b[0], Rect2())
				continue
			if mirrored:
				target.add_triangle(near + 3, near + 2, near)
				target.add_triangle(near + 3, near, near + 1)
			else:
				target.add_triangle(near + 2, near + 3, near + 1)
				target.add_triangle(near + 2, near + 1, near)


func _build_junction(builder: Builder, junction: RoadJunction) -> void:
	var target: SurfaceBuilder = builder.road(junction.surface)
	var count: int = junction.outline.size()
	var center: int = target.add_vertex(junction.center - builder.origin, Vector3.UP, Vector2.ZERO)
	target.add_custom(Vector4(0.0, 0.0, _NO_YIELD, _NO_YIELD))
	var flat: PackedVector2Array = []
	for point: Vector3 in junction.outline:
		flat.append(Vector2(point.x, point.z))
		target.add_vertex(point - builder.origin, Vector3.UP, Vector2(1.0, 1.0))
		target.add_custom(Vector4(0.0, 0.0, _NO_YIELD, _NO_YIELD))
	# Umriss läuft gegen den Uhrzeigersinn, Vorderseiten im Uhrzeigersinn.
	if _is_visible_from(flat, Vector2(junction.center.x, junction.center.z)):
		for index: int in count:
			target.add_triangle(center, center + 1 + (index + 1) % count, center + 1 + index)
	else:
		_triangulate(target, flat, center + 1)
	_build_junction_skirt(target, junction, flat, center + 1)
	for index: int in junction.corners.size():
		_build_corner(builder, junction.corners[index], junction.corner_sidewalks[index])


## Ob ein Dreiecksfächer um [param center] den ganzen Umriss überdeckungsfrei füllt.
static func _is_visible_from(outline: PackedVector2Array, center: Vector2) -> bool:
	for index: int in outline.size():
		if (outline[index - 1] - center).cross(outline[index] - center) > 0.0001:
			return false
	return true


static func _triangulate(target: SurfaceBuilder, flat: PackedVector2Array, first: int) -> void:
	var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(flat)
	for index: int in range(0, triangles.size(), 3):
		var a: int = triangles[index]
		var b: int = triangles[index + 1]
		var c: int = triangles[index + 2]
		if (flat[b] - flat[a]).cross(flat[c] - flat[a]) < 0.0:
			target.add_triangle(first + a, first + c, first + b)
		else:
			target.add_triangle(first + a, first + b, first + c)


## Schmaler, abfallender Saum unter den Anschlüssen; schließt Haarfugen zu den
## Straßen, deren Querschnitt eigene Eckpunkte hat.
func _build_junction_skirt(
	target: SurfaceBuilder, junction: RoadJunction, flat: PackedVector2Array, first: int
) -> void:
	var count: int = flat.size()
	var origin: Vector3 = target.vertices[first] - junction.outline[0]
	var skirt: int = target.vertices.size()
	for index: int in count:
		var along: Vector2 = (flat[(index + 1) % count] - flat[index - 1]).normalized()
		var outward: Vector2 = Vector2(-along.y, along.x)
		target.add_vertex(
			junction.outline[index] + origin + Vector3(outward.x, -0.16, outward.y) * 0.3,
			Vector3.UP, Vector2(1.0, 1.0)
		)
		target.add_custom(Vector4(0.0, 0.0, _NO_YIELD, _NO_YIELD))
	for index: int in count:
		var next: int = (index + 1) % count
		target.add_triangle(first + index, first + next, skirt + next)
		target.add_triangle(first + index, skirt + next, skirt + index)


## Richtung von der Fahrbahn weg an jedem Punkt einer Bordsteinkurve.
static func corner_directions(corner: PackedVector3Array) -> PackedVector3Array:
	var outward: PackedVector3Array = []
	for index: int in corner.size():
		var before: Vector3 = corner[maxi(index - 1, 0)]
		var after: Vector3 = corner[mini(index + 1, corner.size() - 1)]
		var direction: Vector3 = after - before
		outward.append(Vector3(-direction.z, 0.0, direction.x).normalized())
	return outward


func _build_corner(builder: Builder, corner: PackedVector3Array, sidewalks: Vector2) -> void:
	if corner.size() < 2:
		return
	var outward: PackedVector3Array = corner_directions(corner)
	var along: PackedFloat32Array = [0.0]
	for index: int in range(1, corner.size()):
		along.append(along[-1] + corner[index - 1].distance_to(corner[index]))
	var widths: PackedFloat32Array = corner_widths(corner, sidewalks)
	var joined: PackedByteArray = []
	for index: int in corner.size():
		joined.append(_is_at_yard(corner[index], outward[index] * (widths[index] + _YARD_PROBE)))
	_extrude_edge(builder, corner, outward, widths, along, joined, false)


func _build_bridge(builder: Builder, geometry: RoadGeometry, from: int, to: int) -> void:
	var segment: RoadSegment = geometry.segment
	var edge: float = segment.width * 0.5 + _BRIDGE_EDGE
	var inner: float = segment.width * 0.5
	var concrete: SurfaceBuilder = builder.parts[_Material.CONCRETE]
	# Umlaufendes Kappen- und Unterbauprofil, von links außen nach rechts außen.
	var profile: PackedVector2Array = [
		Vector2(inner, -0.02), Vector2(inner, 0.16), Vector2(edge, 0.18),
		Vector2(edge, -_BRIDGE_DEPTH), Vector2(-edge, -_BRIDGE_DEPTH), Vector2(-edge, 0.18),
		Vector2(-inner, 0.16), Vector2(-inner, -0.02)
	]
	for step: int in range(from, to):
		for index: int in profile.size() - 1:
			var a: Vector2 = profile[index]
			var b: Vector2 = profile[index + 1]
			concrete.add_quad(
				_on_section(builder, geometry, step + 1, a), _on_section(builder, geometry, step + 1, b),
				_on_section(builder, geometry, step, b), _on_section(builder, geometry, step, a),
				Rect2(0.0, geometry.distances[step], a.distance_to(b),
					geometry.distances[step + 1] - geometry.distances[step])
			)
	for side: float in [-1.0, 1.0] as Array[float]:
		_build_railing(builder, geometry, from, to, side * (inner + _RAILING_GAP))
	_build_supports(builder, geometry, from, to)


func _on_section(
	builder: Builder, geometry: RoadGeometry, index: int, offset: Vector2
) -> Vector3:
	return (
		geometry.points[index] - builder.origin
		+ geometry.sides[index] * offset.x + Vector3.UP * offset.y
	)


func _build_railing(
	builder: Builder, geometry: RoadGeometry, from: int, to: int, offset: float
) -> void:
	var metal: SurfaceBuilder = builder.parts[_Material.METAL]
	for step: int in range(from, to):
		for height: float in [0.45, 0.75, _RAILING_HEIGHT] as Array[float]:
			var a: Vector3 = _on_section(builder, geometry, step, Vector2(offset, height))
			var b: Vector3 = _on_section(builder, geometry, step + 1, Vector2(offset, height))
			var thickness: float = 0.035 if height > 1.0 else 0.018
			_add_bar(metal, a, b, thickness)
		var length: float = geometry.distances[step + 1] - geometry.distances[step]
		var next: float = ceilf(geometry.distances[step] / _POST_SPACING) * _POST_SPACING
		while next < geometry.distances[step + 1]:
			var share: float = (next - geometry.distances[step]) / length
			var foot: Vector3 = _on_section(builder, geometry, step, Vector2(offset, 0.1)).lerp(
				_on_section(builder, geometry, step + 1, Vector2(offset, 0.1)), share
			)
			_add_bar(metal, foot, foot + Vector3.UP * (_RAILING_HEIGHT - 0.1), 0.025)
			next += _POST_SPACING


static func _add_bar(target: SurfaceBuilder, a: Vector3, b: Vector3, half_width: float) -> void:
	var direction: Vector3 = b - a
	var axis: Vector3 = direction.normalized()
	var helper: Vector3 = Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u: Vector3 = axis.cross(helper).normalized() * half_width
	var v: Vector3 = u.cross(axis).normalized() * half_width
	target.add_box((a + b) * 0.5, Basis(u, v, -direction * 0.5))


## Widerlager an beiden Enden und Pfeiler bei längeren Brücken.
func _build_supports(builder: Builder, geometry: RoadGeometry, from: int, to: int) -> void:
	var last: int = geometry.points.size() - 1
	var half: float = geometry.segment.width * 0.5 + _BRIDGE_EDGE
	if from == 0:
		_add_support(builder, geometry, 0, half, 0.5)
	if to == last:
		_add_support(builder, geometry, last, half, 0.5)
	if geometry.length() < _PIER_SPACING * 1.8:
		return
	# Hohe Talbrücken haben entsprechend weite Felder.
	var middle: Vector3 = geometry.sample(geometry.length() * 0.5, 0.0)
	var clearance: float = middle.y - _world.height_at(Vector2(middle.x, middle.z))
	var spacing: float = clampf(clearance * 0.9, _PIER_SPACING, _WIDEST_PIER_SPACING)
	var spans: int = maxi(2, roundi(geometry.length() / spacing))
	for pier: int in range(1, spans):
		var at: float = geometry.length() * pier / spans
		for index: int in range(maxi(from, 1), mini(to, last - 1) + 1):
			if (
				geometry.distances[index - 1] < at and at <= geometry.distances[index]
				and not _is_above_road(geometry.points[index])
			):
				_add_support(builder, geometry, index, half * 0.7, 0.45)


## Pfeiler dürfen nicht auf einer unterführten Fahrbahn stehen.
func _is_above_road(place: Vector3) -> bool:
	var flat: Vector2 = Vector2(place.x, place.z)
	for part: Vector3i in WorldIndex.items(_index.roads, WorldStreamer.tile_of(flat)):
		var other: RoadGeometry = _index.geometries[part.x]
		if other.segment.bridge:
			continue
		for index: int in range(part.y + 1, part.z + 1):
			var a: Vector3 = other.points[index - 1]
			var b: Vector3 = other.points[index]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
				flat, Vector2(a.x, a.z), Vector2(b.x, b.z)
			)
			if closest.distance_to(flat) < other.segment.width * 0.5 + 2.0:
				return true
	return false


func _add_support(
	builder: Builder, geometry: RoadGeometry, index: int, half_width: float, half_depth: float
) -> void:
	var top: Vector3 = geometry.points[index]
	var ground: float = _world.height_at(Vector2(top.x, top.z)) - 1.0
	var upper: float = top.y - _BRIDGE_DEPTH + 0.05
	if upper - ground < 0.5:
		return
	var side: Vector3 = geometry.sides[index]
	var forward: Vector3 = side.cross(Vector3.UP)
	builder.parts[_Material.CONCRETE].add_box(
		Vector3(top.x, (upper + ground) * 0.5, top.z) - builder.origin,
		Basis(side * half_width, Vector3.UP * (upper - ground) * 0.5, -forward * half_depth)
	)
