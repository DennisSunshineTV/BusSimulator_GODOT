class_name RoadsideMesher
extends RefCounted
## Alles neben der Fahrbahn: Rinne, Bordstein, Gehweg, Einfassung und Bankett.


## Bauteile in stonework.gdshader; die ersten entsprechen [enum StreetCharacter.Gutter].
enum Stone { NONE, PLATES, SETTS, ROWS, KERB, EDGING, PLATFORM, TACTILE }

const KERB_HEIGHT: float = 0.12
const VERGE: float = 2.8
const PATH_VERGE: float = 1.3
const GUTTER_WIDTH: float = 0.3
const _BEVEL: float = 0.02
## Ab dieser Gehwegbreite hat der Bordstein seine volle Höhe.
const _FULL_KERB_WIDTH: float = 1.0
## Ab dieser Stelle liegen die Profilpunkte des Gehwegs flach.
const _FIRST_FLAT: int = 4
const _CROSSFALL: float = 0.02
## Straßen, die um mindestens x und höchstens y Meter tiefer liegen, führen unten hindurch.
const _PASSAGE: Vector2 = Vector2(1.5, 9.0)

var _world: WorldData
var _index: WorldIndex
var _target: RoadSurfaces


func _init(world: WorldData, index: WorldIndex, target: RoadSurfaces) -> void:
	_world = world
	_index = index
	_target = target


## Läuft der Gehweg aus, senkt sich der Bordstein auf Fahrbahnhöhe ab.
static func _kerb_top(sidewalk: float, kerb: float) -> float:
	return KERB_HEIGHT * kerb * clampf(sidewalk / _FULL_KERB_WIDTH, 0.0, 1.0)


## Höhe des Gehwegs über dem Fahrbahnrand, [param lateral] Meter von ihm entfernt. An
## Absenkungen bleibt der äußere Rand, wo er ist.
static func walk_height(sidewalk: float, kerb: float, lateral: float) -> float:
	var outer: float = RoadEdge.outer_width(sidewalk)
	var high: float = _kerb_top(sidewalk, maxf(kerb, 1.0)) + _CROSSFALL * outer
	return lerpf(
		_kerb_top(sidewalk, kerb), high,
		clampf(inverse_lerp(RoadEdge.KERB_WIDTH, outer, lateral), 0.0, 1.0)
	)


func add(edge: RoadEdge) -> void:
	if edge.line.size() < 2:
		return
	_refine_beside_bridges(edge)
	if edge.has_sidewalk():
		_add_walk(edge)
	else:
		_add_verge(edge)


## Bankett ohne Gehweg: erst Schotter, dann bewachsen.
func _add_verge(edge: RoadEdge) -> void:
	var profiles: Array[PackedVector2Array] = []
	for index: int in edge.line.size():
		var foot: Vector2 = _foot_of(edge, index, 0.0, edge.verge, -0.75)
		profiles.append(PackedVector2Array([Vector2(-0.06, -0.012), Vector2(foot.x * 0.4, -0.1), foot]))
	_add_strip(edge, profiles, 0, RoadSurfaces.Part.VERGE, [_gravel(1.0), _gravel(0.3)])
	_add_strip(edge, profiles, 1, RoadSurfaces.Part.VERGE, [_gravel(0.3), _gravel(0.0)])


static func _gravel(share: float) -> Color:
	return Color(share, 1.0, 0.0)


func _add_walk(edge: RoadEdge) -> void:
	const RAISE: float = 0.003
	const BANK: float = 2.4
	var profiles: Array[PackedVector2Array] = []
	for index: int in edge.line.size():
		var sidewalk: float = edge.sidewalks[index]
		var outer: float = RoadEdge.outer_width(sidewalk)
		var kerb: float = _kerb_top(sidewalk, edge.kerbs[index])
		var paving_end: float = outer - RoadEdge.EDGING_WIDTH
		var edge_height: float = walk_height(sidewalk, edge.kerbs[index], outer)
		var rise: float = 0.0 if edge.gutter_rises.is_empty() else edge.gutter_rises[index]
		profiles.append(PackedVector2Array([
			Vector2(-GUTTER_WIDTH, RAISE + rise), Vector2(0.0, RAISE), Vector2(0.0, -0.04),
			Vector2(0.0, maxf(kerb - _BEVEL, 0.0)), Vector2(_BEVEL, kerb), Vector2(RoadEdge.KERB_WIDTH, kerb),
			Vector2(paving_end, walk_height(sidewalk, edge.kerbs[index], paving_end)),
			Vector2(outer, edge_height),
			_foot_of(edge, index, outer, BANK, -0.55)
		]))
	if edge.character.gutter != StreetCharacter.Gutter.NONE:
		_add_stones(edge, profiles, 0, edge.character.gutter as Stone, 0.0)
	var stone: Stone = Stone.PLATFORM if edge.is_platform else Stone.KERB
	_add_stones(edge, profiles, 2, stone, 0.0)
	_add_stones(edge, profiles, 3, stone, KERB_HEIGHT)
	_add_stones(edge, profiles, 4, stone, KERB_HEIGHT + _BEVEL)
	_add_strip(edge, profiles, 5, RoadSurfaces.WALKS[edge.character.walk], [Color.WHITE, Color.WHITE])
	_add_stones(edge, profiles, 6, Stone.EDGING, 0.0)
	_add_strip(edge, profiles, 7, RoadSurfaces.Part.VERGE, [_gravel(0.0), _gravel(0.0)])
	if edge.is_platform:
		_add_guidance(edge)


## Neben einer Unterführung stehen die Querschnitte dicht. Sonst spannte sich die Böschung vom Ende
## der Brücke schräg über die Straße darunter.
func _refine_beside_bridges(edge: RoadEdge) -> void:
	const SPACING: float = 0.5
	const PROBES: int = 4
	for step: int in range(edge.line.size() - 2, -1, -1):
		var width: float = RoadEdge.outer_width(edge.sidewalks[step]) + edge.verge if edge.has_sidewalk() else edge.verge
		if minf(_foot_height(edge, step, width, 0.0), _foot_height(edge, step + 1, width, 0.0)) > -_PASSAGE.x:
			continue
		for probe: int in PROBES + 1:
			var share: float = probe / float(PROBES)
			var inner: Vector3 = edge.line[step].lerp(edge.line[step + 1], share)
			var out: Vector3 = edge.outward[step].lerp(edge.outward[step + 1], share)
			if _has_road_below(inner) or _has_road_below(inner + out * width):
				edge.refine(step, SPACING)
				break


## Ob unter einer Stelle oder dicht neben ihr eine tiefer liegende Straße hindurchführt.
func _has_road_below(place: Vector3) -> bool:
	const CLEARANCE: float = 0.6
	var middle: float = (_PASSAGE.x + _PASSAGE.y) * 0.5
	return _index.lane_at(place + Vector3.DOWN * middle, null, middle - _PASSAGE.x, CLEARANCE) != null


## Fuß der Böschung, die [param from] Meter neben der Fahrbahn beginnt und [param width] breit ist.
## Neben einer tiefer liegenden Straße endet sie vorher und fällt steil ab wie eine Stützmauer.
func _foot_of(edge: RoadEdge, index: int, from: float, width: float, usual: float) -> Vector2:
	const STEP: float = 0.2
	const LEAST: float = 0.1
	var height: float = _foot_height(edge, index, from + width, usual)
	if height > -_PASSAGE.x:
		return Vector2(from + width, height)
	var reach: float = LEAST
	while reach < width:
		if _has_road_below(edge.at(index, from + reach, 0.0)):
			# Schon am Anfang über der unteren Straße: Dort hängt nur die Kante über.
			return Vector2(from + LEAST, usual) if reach <= LEAST else Vector2(
				from + reach - STEP * 0.5, _foot_height(edge, index, from + reach - STEP * 0.5, usual)
			)
		reach += STEP
	return Vector2(from + width, height)


## Liegt das Gelände tiefer als das Bankett, reicht die Böschung bis dorthin; sonst klaffte
## darunter eine Lücke.
func _foot_height(edge: RoadEdge, index: int, lateral: float, usual: float) -> float:
	const BELOW_GROUND: float = 0.2
	const DEEPEST: float = -7.0
	var foot: Vector3 = edge.at(index, lateral, 0.0)
	var ground: float = _world.surface_height_at(Vector2(foot.x, foot.z)) - foot.y
	return clampf(ground - BELOW_GROUND, DEEPEST, usual)


func _add_stones(
	edge: RoadEdge, profiles: Array[PackedVector2Array], at: int, stone: Stone, across: float
) -> void:
	var color: Color = stone_color(stone, edge.character)
	_add_strip(edge, profiles, at, RoadSurfaces.Part.STONE, [color, color], across)


## Bauteil, Zufallsbasis und Alter für den Shader.
static func stone_color(stone: Stone, character: StreetCharacter) -> Color:
	return Color(stone * 0.1, character.variation, character.age)


## Bahn zwischen den Profilpunkten [param at] und [param at] + 1. [param across] ist deren
## Abstand vom Anfang des Bauteils, bei negativem Wert zählt der Abstand zur Fahrbahn.
func _add_strip(
	edge: RoadEdge, profiles: Array[PackedVector2Array], at: int, part: RoadSurfaces.Part,
	colors: PackedColorArray, across: float = -1.0
) -> void:
	var target: SurfaceBuilder = _target.parts[part]
	var first: int = target.vertices.size()
	for index: int in edge.line.size():
		var a: Vector2 = profiles[index][at]
		var b: Vector2 = profiles[index][at + 1]
		var direction: Vector2 = (b - a).normalized()
		var normal: Vector3 = (edge.outward[index] * -direction.y + Vector3.UP * direction.x).normalized()
		var start: float = across if across >= 0.0 else a.x
		for corner: int in 2:
			var point: Vector2 = a if corner == 0 else b
			target.add_vertex(
				edge.at(index, point.x, point.y) - _target.origin, normal,
				Vector2(start + a.distance_to(b) * corner, edge.along[index]), colors[corner]
			)
	for step: int in edge.line.size() - 1:
		var near: int = first + step * 2
		if part == RoadSurfaces.Part.VERGE and edge.joined[step] == 1 and edge.joined[step + 1] == 1:
			_target.covered.add_quad(
				target.vertices[near], target.vertices[near + 1], target.vertices[near + 3],
				target.vertices[near + 2], Rect2()
			)
			continue
		var corners: PackedInt32Array = [near + 2, near + 3, near + 1, near + 2, near + 1, near]
		if edge.is_mirrored:
			corners = [near + 3, near + 2, near, near + 3, near, near + 1]
		for corner: int in [0, 3] as Array[int]:
			if edge.is_tangled and at >= _FIRST_FLAT:
				_add_facing_up(target, corners[corner], corners[corner + 1], corners[corner + 2])
			else:
				target.add_triangle(corners[corner], corners[corner + 1], corners[corner + 2])


## Wo sich Querschnitte überschneiden, zeigt die Fläche nach unten. Gewendet und etwas tiefer
## schließt sie die Lücke, ohne mit den übrigen zu flimmern.
static func _add_facing_up(target: SurfaceBuilder, a: int, b: int, c: int) -> void:
	const LOWER: float = 0.012
	var normal: Vector3 = (target.vertices[c] - target.vertices[a]).cross(target.vertices[b] - target.vertices[a])
	if normal.y >= 0.0:
		target.add_triangle(a, b, c)
		return
	var turned: PackedInt32Array = []
	for corner: int in [a, c, b] as Array[int]:
		turned.append(target.add_vertex(
			target.vertices[corner] + Vector3.DOWN * LOWER, Vector3.UP, target.uvs[corner], target.colors[corner]
		))
	target.add_triangle(turned[0], turned[1], turned[2])


## Stirnfläche, wo der Gehweg am Abschnittsende nicht weitergeführt wird.
func add_end(edge: RoadEdge, at_end: bool) -> void:
	const DEPTH: float = 0.3
	var index: int = edge.line.size() - 1 if at_end else 0
	var sidewalk: float = edge.sidewalks[index]
	if sidewalk <= 0.0:
		return
	var outer: float = RoadEdge.outer_width(sidewalk)
	var kerb: float = edge.kerbs[index]
	var corners: PackedVector3Array = [
		edge.at(index, 0.0, _kerb_top(sidewalk, kerb)),
		edge.at(index, outer, walk_height(sidewalk, kerb, outer)),
		edge.at(index, outer, -DEPTH), edge.at(index, 0.0, -DEPTH)
	]
	for corner: int in corners.size():
		corners[corner] -= _target.origin
	if edge.is_mirrored != at_end:
		corners.reverse()
	_target.parts[RoadSurfaces.Part.STONE].add_quad(
		corners[0], corners[1], corners[2], corners[3], Rect2(0.0, 0.2, outer, 0.42),
		stone_color(Stone.KERB, edge.character)
	)


## Rillenplatten an der Haltestelle: ein Leitstreifen am Bord und ein Feld an der vorderen Tür.
func _add_guidance(edge: RoadEdge) -> void:
	const NARROWEST: float = 1.4
	const STRIP: Vector2 = Vector2(0.6, 0.9)
	const FIELD: Vector2 = Vector2(0.9, 1.5)
	const FIELD_HALF: float = 0.45
	for index: int in range(1, edge.line.size()):
		var is_level: bool = minf(edge.kerbs[index - 1], edge.kerbs[index]) > KerbPlan.RAISED - 0.05
		if is_level and minf(edge.sidewalks[index - 1], edge.sidewalks[index]) >= NARROWEST:
			_add_plate(edge, edge.along[index - 1], edge.along[index], STRIP)
	if not is_nan(edge.door):
		var spot: int = clampi(edge.along.bsearch(edge.door), 1, edge.along.size() - 1)
		if edge.sidewalks[spot] >= FIELD.y + 0.2:
			_add_plate(edge, edge.door - FIELD_HALF, edge.door + FIELD_HALF, FIELD)


## Rechteck dicht über dem Gehweg; [param span] nennt Abstände vom Fahrbahnrand.
func _add_plate(edge: RoadEdge, from: float, to: float, span: Vector2) -> void:
	const LIFT: float = 0.004
	var corners: PackedVector3Array = [
		_on_walk(edge, from, span.x), _on_walk(edge, from, span.y),
		_on_walk(edge, to, span.y), _on_walk(edge, to, span.x)
	]
	for corner: int in corners.size():
		corners[corner] += Vector3.UP * LIFT - _target.origin
	var target: SurfaceBuilder = _target.parts[RoadSurfaces.Part.STONE]
	var first: int = target.vertices.size()
	for corner: int in 4:
		target.add_vertex(
			corners[corner], Vector3.UP,
			Vector2(span.x if corner in [0, 3] else span.y, from if corner < 2 else to),
			stone_color(Stone.TACTILE, edge.character)
		)
	if edge.is_mirrored:
		target.add_triangle(first, first + 1, first + 2)
		target.add_triangle(first, first + 2, first + 3)
	else:
		target.add_triangle(first, first + 2, first + 1)
		target.add_triangle(first, first + 3, first + 2)


func _on_walk(edge: RoadEdge, distance: float, lateral: float) -> Vector3:
	var index: int = clampi(edge.along.bsearch(distance), 1, edge.along.size() - 1)
	var share: float = inverse_lerp(edge.along[index - 1], edge.along[index], distance)
	var kerb: float = lerpf(edge.kerbs[index - 1], edge.kerbs[index], share)
	var height: float = walk_height(edge.sidewalks[index], kerb, lateral)
	return edge.at(index - 1, lateral, height).lerp(edge.at(index, lateral, height), share)
