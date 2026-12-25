class_name BusModel
extends Node3D
## Sichtbarer Bus. Die Teile entstehen im Hintergrund als [BusModel.Blueprint] und
## hängen entweder gerade aufgereiht an diesem Node oder an den Wagenteilen eines [Bus].


class Blueprint:
	extends RefCounted
	var spec: BusSpec
	var plans: Array[BodyPlan] = []
	var exteriors: Array[PartSet] = []
	var interiors: Array[PartSet] = []
	var seats: SeatPlan
	var seat_parts: Array[PartSet] = []
	var steering_wheel: PartSet
	var doors: Array[BusDoor.Draft] = []
	var single_wheel: PartSet
	var twin_wheel: PartSet
	## Eine Stellung der Scheibenwischer je Eintrag.
	var wipers: Array[SurfaceBuilder] = []


var spec: BusSpec
var materials: BusMaterials
var display: BusDisplay = BusDisplay.new()
## Ein Node je Wagenteil; Ursprung wie bei [BusSection].
var bodies: Array[Node3D] = []
var doors: Array[BusDoor] = []
var cluster: InstrumentPanel = InstrumentPanel.new()
var mirrors: Array[BusMirror] = []
## Instrumente und Spiegel werden nur im Cockpit gezeichnet.
var is_cockpit_visible: bool = false:
	set(value):
		is_cockpit_visible = value
		_cluster_view.render_target_update_mode = SubViewport.UPDATE_ONCE

## Links, rechts und seltener innen.
const _MIRROR_ORDER: Array[int] = [0, 1, 0, 1, 2]
const _INSIDE_MIRROR: int = 2
const _REVEALING_BEND: float = deg_to_rad(5.0)
const _CLUSTER_SECONDS: float = 1.0 / 30.0
const _SCREEN_SECONDS: float = 0.25
## Zwischen diesen Stellen hinter der Front nimmt die Deckenbeleuchtung zu.
const _CABIN_LIGHT: Vector2 = Vector2(0.2, 3.6)

var _cluster_view: SubViewport = SubViewport.new()
var _cluster_age: float = 0.0
var _screen: PassengerScreen = PassengerScreen.new()
var _screen_view: SubViewport = SubViewport.new()
var _screen_age: float = 0.0
var _mirror_turn: int = 0
var _lights: BusLights
var _wheels: Array[Node3D] = []
var _bellows: Array[BusBellows] = []
var _steering_wheel: Node3D
var _steering_rest: Basis
var _wiper: MeshInstance3D = MeshInstance3D.new()
var _wiper_stages: Array[ArrayMesh] = []
var _spray: Array[BusSpray] = []
var _parked_wipers: WiperDrive = WiperDrive.new()


## Berechnet alle Formen; für Hintergrundthreads geeignet.
static func draft(which: BusSpec.Id) -> Blueprint:
	var result: Blueprint = Blueprint.new()
	result.spec = BusSpec.create(which)
	result.seats = SeatPlan.create(result.spec)
	for index: int in result.spec.segments.size():
		var plan: BodyPlan = BodyPlan.create(result.spec, index)
		result.plans.append(plan)
		result.exteriors.append(BodyMesher.build(plan))
		result.interiors.append(InteriorMesher.build(plan, result.seats))
		if index == 0:
			result.interiors.append(CabMesher.build(plan))
		for door: BusSpec.Door in plan.doors():
			result.doors.append(BusDoor.draft(plan, door))
	result.steering_wheel = SteeringWheelMesher.build()
	result.wipers = WiperMesher.build(result.plans[0])
	for is_aisle: bool in [false, true] as Array[bool]:
		result.seat_parts.append(
			SeatMesher.build_coach(is_aisle) if which == BusSpec.Id.COACH
			else SeatMesher.build_city(is_aisle)
		)
	result.single_wheel = WheelMesher.build(result.spec.wheel_radius, false)
	result.twin_wheel = WheelMesher.build(result.spec.wheel_radius, true)
	return result


static func create(blueprint: Blueprint) -> BusModel:
	var model: BusModel = BusModel.new()
	model.spec = blueprint.spec
	model.materials = BusMaterials.create(blueprint.spec)
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.add_child(model.display)
	model.materials.display_content = model.display.get_texture()
	model._add_view(model._cluster_view, model.cluster, InstrumentPanel.SIZE, PartSet.CLUSTER)
	model._add_view(model._screen_view, model._screen, PassengerScreen.EXTENT, PartSet.SCREEN)
	for index: int in blueprint.plans.size():
		model._add_body(blueprint, index)
	model._lights = BusLights.create(blueprint.plans, model)
	return model


func _add_body(blueprint: Blueprint, index: int) -> void:
	var plan: BodyPlan = blueprint.plans[index]
	var body: Node3D = blueprint.exteriors[index].instantiate(materials)
	body.name = "Body%d" % index
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body.position.z = plan.middle
	add_child(body)
	bodies.append(body)
	_add_wheels(blueprint, plan, body)
	_add_seats(blueprint, plan, body)
	_add_plates(plan, body)
	# Das Cockpit steht in der Liste direkt hinter dem ersten Innenraum.
	var first: int = 0 if index == 0 else index + 1
	var lit_from: Vector2 = Vector2(plan.z(_CABIN_LIGHT.x), plan.z(_CABIN_LIGHT.y))
	for part: int in range(first, index + 2):
		var interior: Node3D = blueprint.interiors[part].instantiate(materials, true, _interior_layer(index))
		if index == 0:
			PartSet.fade_cabin_light(interior, lit_from)
		body.add_child(interior)
	if index == 0:
		_steering_wheel = blueprint.steering_wheel.instantiate(materials, true, RenderLayers.INTERIOR)
		_steering_wheel.transform = SteeringWheelMesher.place(plan)
		_steering_rest = _steering_wheel.basis
		PartSet.fade_cabin_light(_steering_wheel, lit_from)
		body.add_child(_steering_wheel)
		_add_wipers(blueprint, body)
		for side: float in [-1.0, 1.0] as Array[float]:
			_add_mirror(plan, body, MirrorMesher.place(plan, side), MirrorMesher.SIZE, BusMirror.CONVEX)
		_add_mirror(
			plan, body, MirrorMesher.inside_place(plan), MirrorMesher.INSIDE_SIZE,
			BusMirror.SLIGHTLY_CONVEX
		)
	else:
		var bellows: BusBellows = BusBellows.new()
		bellows.setup(blueprint.plans[index - 1], plan, materials)
		bodies[index - 1].add_child(bellows)
		_bellows.append(bellows)
	for sheet: BusDoor.Draft in blueprint.doors:
		if spec.segment_of(sheet.door.station) == index:
			var door: BusDoor = BusDoor.new()
			door.setup(sheet, materials)
			if index == 0:
				door.fade_cabin_light(lit_from)
			body.add_child(door)
			doors.append(door)


static func _interior_layer(section: int) -> int:
	return RenderLayers.CAB if section == 0 else RenderLayers.INTERIOR


func _add_wipers(blueprint: Blueprint, body: Node3D) -> void:
	for stage: SurfaceBuilder in blueprint.wipers:
		var mesh: ArrayMesh = ArrayMesh.new()
		stage.append_to(mesh, materials.of(PartSet.TRIM))
		_wiper_stages.append(mesh)
	_wiper.mesh = _wiper_stages[0]
	_wiper.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body.add_child(_wiper)


## Gischt hinter der letzten Achse jedes Wagenteils, nur für fahrende Busse.
func add_spray() -> void:
	for index: int in bodies.size():
		var segment: BusSpec.Segment = spec.segments[index]
		var spray: BusSpray = BusSpray.new()
		var station: float = segment.axles[-1].station + spec.wheel_radius
		spray.setup(Vector3(0.0, 0.18, station - segment.middle()))
		bodies[index].add_child(spray)
		_spray.append(spray)


## Wasser und Wischer auf den Scheiben.
func show_weather(wipers: WiperDrive, speed: float) -> void:
	var rate: float = Atmosphere.glass_rate()
	materials.show_wipers(wipers, rate, speed)
	materials.set_screen_level(Atmosphere.screen_level())
	_wiper.mesh = _wiper_stages[roundi(wipers.share() * (_wiper_stages.size() - 1))]


func _add_mirror(
	plan: BodyPlan, body: Node3D, place: Transform3D, size: Vector2, convexity: float
) -> void:
	var mirror: BusMirror = BusMirror.new()
	mirror.setup(place, size, convexity, spec.driver_eye() - Vector3(0.0, 0.0, plan.middle))
	body.add_child(mirror)
	mirrors.append(mirror)


func _add_wheels(blueprint: Blueprint, plan: BodyPlan, body: Node3D) -> void:
	for axle: BusSpec.Axle in plan.segment.axles:
		var parts: PartSet = blueprint.twin_wheel if axle.twin_tires else blueprint.single_wheel
		var mesh: ArrayMesh = parts.to_mesh(materials)
		for side: float in [-1.0, 1.0] as Array[float]:
			var hub: Node3D = Node3D.new()
			hub.position = Vector3(side * wheel_offset(), spec.wheel_radius, plan.z(axle.station))
			var wheel: MeshInstance3D = MeshInstance3D.new()
			wheel.mesh = mesh
			wheel.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			hub.add_child(wheel)
			if side < 0.0:
				wheel.rotation.y = PI
			body.add_child(hub)
			_wheels.append(hub)


func _add_seats(blueprint: Blueprint, plan: BodyPlan, body: Node3D) -> void:
	for kind: int in 2:
		var places: Array[SeatPlan.Seat] = blueprint.seats.in_section(plan.index).filter(
			func(seat: SeatPlan.Seat) -> bool: return seat.is_aisle == (kind == 1)
		)
		if places.is_empty():
			continue
		var instances: MultiMesh = MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = blueprint.seat_parts[kind].to_mesh(materials)
		instances.instance_count = places.size()
		for number: int in places.size():
			var place: Vector3 = places[number].place
			place.z = plan.z(place.z)
			instances.set_instance_transform(number, Transform3D(Basis.IDENTITY, place))
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = instances
		node.layers = _interior_layer(plan.index)
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		body.add_child(node)


func _add_view(view: SubViewport, content: Control, extent: Vector2, id: StringName) -> void:
	view.size = Vector2i(extent)
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.add_child(content)
	add_child(view)
	materials.set_screen(id, view.get_texture())


## Beschildert den Bus außen und innen.
func show_route(line: String, destination: String) -> void:
	display.show_text(line, destination)
	if _screen.show_route(line, destination):
		_screen_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Beschriftet die Kennzeichen; das hintere gehört zum letzten Wagenteil.
func _add_plates(plan: BodyPlan, body: Node3D) -> void:
	for panel: BodyPanel in [plan.front, plan.rear] as Array[BodyPanel]:
		if panel == null:
			continue
		var place: Transform3D = FittingKit.plate_place(
			panel, FrontMesher.style_of(plan).plate_y, FrontMesher.PLATE_LIFT
		) if panel == plan.front else FittingKit.plate_place(
			panel, RearMesher.plate_y(spec), RearMesher.PLATE_LIFT
		)
		var text: String = "MYK BS %d" % (12 * (spec.id + 1))
		var label: Label3D = LabelSpec.create(text, place.origin, place.basis, 0.072, 0.42).instantiate()
		label.visibility_range_end = 60.0
		body.add_child(label)


## Überträgt den Zustand des Busses auf Räder, Türen, Leuchten und Instrumente.
func show_state(bus: Bus, delta: float) -> void:
	var number: int = 0
	for section: BusSection in bus.sections:
		for wheel: BusWheel in section.wheels:
			var hub: Node3D = _wheels[number]
			hub.position.y = spec.wheel_radius + wheel.compression
			hub.basis = Basis(Vector3.UP, -wheel.steer) * Basis(Vector3.RIGHT, -wheel.spin)
			number += 1
	for index: int in doors.size():
		doors[index].set_opening(bus.equipment.door_opening[index])
	_steering_wheel.basis = _steering_rest * Basis(Vector3.UP, -bus.steering.wheel_angle())
	for index: int in _bellows.size():
		_bellows[index].update(
			bus.sections[index].get_global_transform_interpolated(),
			bus.sections[index + 1].get_global_transform_interpolated()
		)
	_lights.show_state(bus)
	bus.equipment.wipers.update(delta, Atmosphere.glass_rate())
	show_weather(bus.equipment.wipers, bus.speed)
	for spray: BusSpray in _spray:
		spray.update(bus.speed, Atmosphere.ground)
	_screen_age += delta
	if _screen_age >= _SCREEN_SECONDS:
		_screen_age = 0.0
		if _screen.show_state(bus.equipment):
			_screen_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not is_cockpit_visible:
		return
	_cluster_age += delta
	if _cluster_age >= _CLUSTER_SECONDS:
		_cluster_age = 0.0
		cluster.bus = bus
		cluster.queue_redraw()
		_cluster_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Je Bild ein Spiegel hält die Kosten niedrig.
	_mirror_turn = (_mirror_turn + 1) % _MIRROR_ORDER.size()
	var mirror: BusMirror = mirrors[_MIRROR_ORDER[_mirror_turn]]
	mirror.shows_interior = _MIRROR_ORDER[_mirror_turn] == _INSIDE_MIRROR or _is_bent(bus)
	mirror.render(bus.sections[0].get_global_transform_interpolated())


## Ob die hinteren Wagenteile so schräg stehen, dass man im Außenspiegel durch ihre Fenster sieht.
static func _is_bent(bus: Bus) -> bool:
	var ahead: Vector3 = bus.sections[0].global_basis.z
	for index: int in range(1, bus.sections.size()):
		if ahead.angle_to(bus.sections[index].global_basis.z) > _REVEALING_BEND:
			return true
	return false


## Beleuchtung und nasse Scheiben eines abgestellten Busses nach Tageszeit und Wetter.
func show_parked(delta: float) -> void:
	_parked_wipers.mode = WiperDrive.Mode.OFF
	_parked_wipers.update(delta, Atmosphere.glass_rate())
	show_weather(_parked_wipers, 0.0)
	_lights.show_parked(Atmosphere.needs_headlights(), Atmosphere.is_dark())


## Stellt Bälge zwischen die aufgereihten Wagenteile, etwa in der Fahrzeugauswahl.
func preview() -> void:
	for index: int in _bellows.size():
		_bellows[index].update(bodies[index].transform, bodies[index + 1].transform)


## Querlage der Radmitte: Der Reifen schließt knapp innerhalb der Karosserie ab.
static func wheel_offset() -> float:
	return BodyShape.HALF_WIDTH - WheelMesher.TIRE_WIDTH * 0.5 - 0.035
