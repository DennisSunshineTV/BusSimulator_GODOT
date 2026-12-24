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
		result.leaves.append(_build_leaf(plan.right, gap, pivot, is_hinged_at_end))
	return result


static func _build_leaf(
	panel: BodyPanel, area: Rect2, pivot: Vector3, is_hinged_at_end: bool
) -> PartSet:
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
	parts.move(-pivot)
	return parts


static func _add_rim(panel: BodyPanel, target: SurfaceBuilder, area: Rect2, inward: bool) -> void:
	panel.add_edge(target, area, 0.0, -_THICKNESS, 0.0, _BLACK, inward)


func setup(p_draft: Draft, materials: BusMaterials) -> void:
	_draft = p_draft
	for index: int in p_draft.leaves.size():
		var leaf: Node3D = p_draft.leaves[index].instantiate(materials)
		leaf.position = p_draft.pivots[index]
		add_child(leaf)
		_leaves.append(leaf)


## Stellung der Tür: 0 geschlossen, 1 offen.
func set_opening(share: float) -> void:
	for index: int in _leaves.size():
		if _draft.style == BusSpec.DoorStyle.SWING:
			_leaves[index].rotation.y = _draft.turns[index] * _SWING_ANGLE * smoothstep(0.0, 1.0, share)
		else:
			var out: float = smoothstep(0.0, 0.3, share) * _PLUG_OUT
			var slide: float = smoothstep(0.22, 1.0, share) * (_draft.door.width + 0.02)
			_leaves[index].position = _draft.pivots[index] + Vector3(out, 0.0, slide)
