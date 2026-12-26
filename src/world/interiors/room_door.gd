class_name RoomDoor
extends Node3D
## Eingangstür eines begehbaren Raums; öffnet sich vor jedem, der hindurch will.

enum Style { SLIDING, HINGED, ROLLING }

const _OPEN_REACH: float = 2.4
const _SECONDS: float = 0.75
const _DEPTH: float = -0.2
const _FRAME: float = 0.055
const _DARK: Color = Color(0.17, 0.18, 0.19)

## Beginnt sich zu öffnen oder zu schließen.
signal moved(is_opening: bool)

var is_open: bool = false
var style: Style
var share: float = 0.0

var _leaves: Array[Node3D] = []
## Verschiebung oder Drehung jedes Flügels im offenen Zustand.
var _travels: PackedFloat32Array = []
var _width: float
var _height: float


## Feste Seitenteile kommen in [param canvas], die Flügel werden eigene Knoten.
static func style_of(plan: InteriorPlan) -> Style:
	if plan.kind == InteriorPlan.Kind.WORKSHOP and plan.door.width() > 2.0:
		return Style.ROLLING
	if plan.door.width() >= 1.45 and plan.kind not in [
		InteriorPlan.Kind.GASTRO, InteriorPlan.Kind.OFFICE, InteriorPlan.Kind.HALL, InteriorPlan.Kind.WORKSHOP
	]:
		return Style.SLIDING
	return Style.HINGED


## Rahmen und stehende Teile gehören zur Raumhülle.
static func add_fixed(canvas: InteriorCanvas, plan: InteriorPlan) -> void:
	var at: Transform3D = RoomShell.frame_of(plan.door)
	var width: float = plan.door.width()
	var height: float = plan.door.high
	var style_used: Style = style_of(plan)
	if style_used == Style.ROLLING:
		canvas.box(
			at, Vector3(0.0, height - 0.13, _DEPTH - 0.12), Vector3(width + 0.2, 0.34, 0.34), Color(0.6, 0.61, 0.62),
			InteriorCanvas.Look.METAL, 0.4, 0
		)
		for side: float in [-1.0, 1.0] as Array[float]:
			canvas.box(
				at, Vector3(side * (width * 0.5 - 0.03), height * 0.5, _DEPTH), Vector3(0.06, height, 0.1),
				Color(0.6, 0.61, 0.62), InteriorCanvas.Look.METAL
			)
		return
	canvas.box(
		at, Vector3(0.0, height - 0.05, _DEPTH), Vector3(width, 0.1, 0.13), _DARK, InteriorCanvas.Look.PAINT, 0.5, 0
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		canvas.box(at, Vector3(side * (width * 0.5 - 0.025), height * 0.5, _DEPTH), Vector3(0.05, height, 0.09), _DARK)
	var fixed: float = fixed_width(width, style_used)
	if fixed > 0.2:
		for side: float in [-1.0, 1.0] as Array[float]:
			var part: Transform3D = at.translated_local(Vector3(side * (width - fixed) * 0.5, 0.0, 0.0))
			RoomShell.add_frame(canvas, part, fixed, height - 0.1, 2.0, _DARK, _FRAME, _DEPTH + 0.045)


## Breite der stehenden Teile zu beiden Seiten.
static func fixed_width(width: float, used: Style) -> float:
	if used == Style.SLIDING:
		return width * 0.25 if width > 2.2 else 0.0
	return maxf(0.0, (width - 2.0) * 0.5) if used == Style.HINGED else 0.0


## Lichte Breite, durch die man gehen kann.
static func clear_width(plan: InteriorPlan) -> float:
	return plan.door.width() - 2.0 * fixed_width(plan.door.width(), style_of(plan)) - 0.1


static func create(plan: InteriorPlan, surface: Material, glass: Material) -> RoomDoor:
	var node: RoomDoor = RoomDoor.new()
	node.name = "RoomDoor"
	node.transform = RoomShell.frame_of(plan.door)
	node.style = style_of(plan)
	node._width = plan.door.width() - 2.0 * fixed_width(plan.door.width(), node.style) - 0.1
	node._height = plan.door.high - 0.11
	match node.style:
		Style.ROLLING:
			node._add_curtain(surface)
		Style.SLIDING:
			for side: float in [-1.0, 1.0] as Array[float]:
				node._add_leaf(
					node._width * 0.5, side * node._width * 0.25, -0.03, 0.0, side * (node._width * 0.5 - 0.02), surface, glass
				)
		_:
			if node._width > 1.35:
				for side: float in [-1.0, 1.0] as Array[float]:
					node._add_leaf(node._width * 0.5, 0.0, 0.0, side, side * 1.6, surface, glass)
			else:
				node._add_leaf(node._width, 0.0, 0.0, -1.0, -1.6, surface, glass)
	return node


## [param hinge] −1 links, +1 rechts, 0 ohne Band: Dann wird der Flügel verschoben.
func _add_leaf(
	width: float, x: float, z: float, hinge: float, travel: float, surface: Material, glass: Material
) -> void:
	var canvas: InteriorCanvas = InteriorCanvas.new()
	var shift: Transform3D = Transform3D(Basis(), Vector3(-hinge * width * 0.5, 0.0, 0.0))
	RoomShell.add_frame(canvas, shift, width, _height, 3.0, _DARK, 0.07, 0.0)
	if hinge != 0.0:
		for face: float in [-0.06, 0.06] as Array[float]:
			canvas.tube(
				shift, Vector3(-hinge * (width * 0.5 - 0.11), 0.75, face), Vector3(-hinge * (width * 0.5 - 0.11), 1.35, face),
				0.016, Color(0.62, 0.63, 0.64)
			)
	var leaf: Node3D = _to_node(canvas, surface, glass)
	leaf.position = Vector3(x + hinge * _width * 0.5, 0.0, _DEPTH + z)
	_leaves.append(leaf)
	_travels.append(travel)


func _add_curtain(surface: Material) -> void:
	var canvas: InteriorCanvas = InteriorCanvas.new()
	var ribs: int = ceili(_height / 0.12)
	for rib: int in ribs:
		var y: float = -_height * (rib + 0.5) / ribs
		canvas.box(
			Transform3D.IDENTITY, Vector3(0.0, y, 0.0), Vector3(_width, _height / ribs - 0.012, 0.03),
			Color(0.68, 0.69, 0.7), InteriorCanvas.Look.METAL, 0.4, 0
		)
		canvas.box(
			Transform3D.IDENTITY, Vector3(0.0, y, 0.0), Vector3(_width, _height / ribs, 0.012), Color(0.4, 0.41, 0.42),
			InteriorCanvas.Look.METAL, 0.2, 0
		)
	var leaf: Node3D = _to_node(canvas, surface, null)
	leaf.position = Vector3(0.0, _height, _DEPTH)
	_leaves.append(leaf)
	_travels.append(0.0)


func _to_node(canvas: InteriorCanvas, surface: Material, glass: Material) -> Node3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	var mesh: ArrayMesh = ArrayMesh.new()
	canvas.solid.append_to(mesh, surface)
	if glass != null:
		canvas.glass.append_to(mesh, glass)
	node.mesh = mesh
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node


## [param visitor] ist der Ort dessen, der hindurch will, in Koordinaten des Raums.
func advance(delta: float, visitor: Vector3) -> void:
	var reach: float = _OPEN_REACH + (0.6 if is_open else 0.0)
	var wants: bool = Vector2(visitor.x, visitor.z).length() < reach
	if wants != is_open:
		is_open = wants
		moved.emit(is_open)
	var target: float = 1.0 if is_open else 0.0
	if share == target:
		return
	share = move_toward(share, target, delta / _SECONDS)
	var eased: float = smoothstep(0.0, 1.0, share)
	for index: int in _leaves.size():
		match style:
			Style.SLIDING:
				var side: float = signf(_travels[index])
				_leaves[index].position.x = side * _width * 0.25 + _travels[index] * eased
			Style.HINGED:
				_leaves[index].rotation.y = -_travels[index] * eased
			Style.ROLLING:
				_leaves[index].scale.y = lerpf(1.0, 0.04, eased)
