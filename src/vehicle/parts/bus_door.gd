class_name BusDoor
extends Node3D
## Eine Tür mit ihren Flügeln. Schwenktüren falten sich nach innen an die Wände,
## die Tür des Reisebusses schiebt sich außen vor den Wagenkasten.


## Im Hintergrund berechnete Flügelformen, relativ zum jeweiligen Drehpunkt.
class Draft:
	extends RefCounted
	var door: BusSpec.Door
	var style: BusSpec.DoorStyle
	var leaves: Array[PartSet] = []
	var pivots: PackedVector3Array = []
	## Drehrichtung je Flügel.
	var turns: PackedFloat32Array = []


const _FRAME: float = 0.055
const _THICKNESS: float = 0.04
const _BLACK: Color = Color(0.045, 0.046, 0.05)
const _RAIL: Color = Color(0.92, 0.6, 0.03)
const _SWING_ANGLE: float = deg_to_rad(88.0)
const _PLUG_OUT: float = 0.13

var _draft: Draft
var _leaves: Array[Node3D] = []


static func draft(plan: BodyPlan, door: BusSpec.Door) -> Draft:
	var result: Draft = Draft.new()
	result.door = door
	result.style = plan.spec.door_style
	var area: Rect2 = plan.door_area(door)
	var width: float = area.size.x / door.leaves
	for leaf: int in door.leaves:
		var part: Rect2 = Rect2(area.position.x + leaf * width, area.position.y, width, area.size.y)
		# u läuft auf der rechten Seite nach vorn: Flügel 0 ist der hintere.
		var is_hinged_at_end: bool = leaf == 1
		var hinge: float = part.end.x - 0.03 if is_hinged_at_end else part.position.x + 0.03
		var pivot: Vector3 = plan.right.point(hinge, 1.0, -_THICKNESS)
		pivot.y = 0.0
		result.pivots.append(pivot)
		result.turns.append(-1.0 if is_hinged_at_end else 1.0)
		var gap: Rect2 = part.grow_individual(-0.003, -0.006, -0.003, -0.002)
		var leaf_parts: PartSet = _build_leaf(plan.right, gap, is_hinged_at_end)
		_add_signs(plan, leaf_parts, gap, leaf, plan.spec.doors.find(door))
		leaf_parts.move(-pivot)
		result.leaves.append(leaf_parts)
	return result


static func _build_leaf(panel: BodyPanel, area: Rect2, is_hinged_at_end: bool) -> PartSet:
	var parts: PartSet = PartSet.new()
	var trim: SurfaceBuilder = parts.on(PartSet.TRIM)
	var frame: Array[Rect2] = [
		Rect2(area.position, Vector2(area.size.x, _FRAME * 1.6)),
		Rect2(area.position.x, area.end.y - _FRAME, area.size.x, _FRAME),
		Rect2(area.position, Vector2(_FRAME, area.size.y)),
		Rect2(area.end.x - _FRAME, area.position.y, _FRAME, area.size.y),
	]
	for bar: Rect2 in frame:
		panel.patch(trim, bar, 0.0, 0.0, _BLACK)
		panel.patch(trim, bar, 0.0, -_THICKNESS, _BLACK, true)
	_add_rim(panel, trim, area, false)
	_add_rim(panel, trim, area.grow_individual(-_FRAME, -_FRAME * 1.6, -_FRAME, -_FRAME), true)
	panel.patch(
		parts.on(PartSet.GLASS), area.grow(-_FRAME * 0.5), 0.0, -_THICKNESS * 0.5,
		Color(area.size.x * 0.1, area.size.y * 0.1, 0.0)
	)
	# Senkrechter Griff innen an der Schließkante.
	var u: float = area.position.x + 0.1 if is_hinged_at_end else area.end.x - 0.1
	var handle: PackedVector3Array = [
		panel.point(u, 0.75, -_THICKNESS), panel.point(u, 0.75, -_THICKNESS - 0.07),
		panel.point(u, 1.55, -_THICKNESS - 0.07), panel.point(u, 1.55, -_THICKNESS),
	]
	ShapeKit.pipe(parts.on(PartSet.RAIL), ShapeKit.rounded_path(handle, 0.05), 0.014, 8, _RAIL)
	# Gummilippe an der Schließkante.
	var lip: float = area.position.x if is_hinged_at_end else area.end.x
	ShapeKit.pipe(
		parts.on(PartSet.RUBBER),
		[panel.point(lip, area.position.y, -0.01), panel.point(lip, 1.4, -0.01), panel.point(lip, area.end.y, -0.01)], 0.008,
		6, _BLACK
	)
	return parts


## Öffnungstaster und Piktogramme außen auf dem Glas.
static func _add_signs(plan: BodyPlan, parts: PartSet, area: Rect2, leaf: int, number: int) -> void:
	var panel: BodyPanel = plan.right
	var middle: float = area.get_center().x
	var symbols: Array[SymbolSheet.Symbol] = [SymbolSheet.Symbol.NO_SMOKING, SymbolSheet.Symbol.NO_FOOD]
	if number == 1 and plan.spec.id != BusSpec.Id.COACH:
		symbols = [SymbolSheet.Symbol.PRAM, SymbolSheet.Symbol.WHEELCHAIR]
		SymbolSheet.add(parts.on(PartSet.SYMBOL), panel.frame(middle, 1.62, -0.012), 0.2, symbols[leaf % 2])
	elif leaf == 0:
		for index: int in symbols.size():
			SymbolSheet.add(
				parts.on(PartSet.SYMBOL), panel.frame(middle - 0.065 + index * 0.13, 1.62, -0.012), 0.1, symbols[index]
			)
	if leaf == plan.spec.doors[number].leaves - 1:
		var spot: Transform3D = panel.frame(area.position.x + 0.115, 1.18, -0.02)
		ShapeKit.lathe(
			parts.on(PartSet.TRIM), spot * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO),
			[Vector2(0.0, 0.022), Vector2(0.036, 0.021), Vector2(0.042, 0.012), Vector2(0.044, -0.01)], 24, _BLACK
		)
		SymbolSheet.add(
			parts.on(PartSet.SYMBOL), spot.translated_local(Vector3(0.0, 0.0, 0.0235)), 0.072, SymbolSheet.Symbol.OPEN_DOOR
		)


static func _add_rim(panel: BodyPanel, target: SurfaceBuilder, area: Rect2, inward: bool) -> void:
	panel.add_edge(target, area, 0.0, -_THICKNESS, 0.0, _BLACK, inward)


func setup(p_draft: Draft, materials: BusMaterials) -> void:
	_draft = p_draft
	for index: int in p_draft.leaves.size():
		var leaf: Node3D = p_draft.leaves[index].instantiate(materials)
		leaf.position = p_draft.pivots[index]
		add_child(leaf)
		_leaves.append(leaf)


## Siehe [method PartSet.fade_cabin_light].
func fade_cabin_light(from: Vector2) -> void:
	for leaf: Node3D in _leaves:
		PartSet.fade_cabin_light(leaf, from)


## Stellung der Tür: 0 geschlossen, 1 offen.
func set_opening(share: float) -> void:
	for index: int in _leaves.size():
		if _draft.style == BusSpec.DoorStyle.SWING:
			_leaves[index].rotation.y = _draft.turns[index] * _SWING_ANGLE * smoothstep(0.0, 1.0, share)
		else:
			var out: float = smoothstep(0.0, 0.3, share) * _PLUG_OUT
			var slide: float = smoothstep(0.22, 1.0, share) * (_draft.door.width + 0.02)
			_leaves[index].position = _draft.pivots[index] + Vector3(out, 0.0, slide)
