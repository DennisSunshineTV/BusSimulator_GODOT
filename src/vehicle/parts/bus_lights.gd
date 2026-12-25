class_name BusLights
extends RefCounted
## Schaltet Leuchten und Lichtkegel nach dem Zustand des Busses.

const _WARM: Color = Color(1.0, 0.93, 0.82)
const _BEAM_ENERGY: float = 85.0
## Nachts ist das Bild stark aufgehellt; am Tag geht der Lichtkegel im Umgebungslicht unter.
const _BEAM_ENERGY_AT_DAY: float = 7.0
const _ENTRY_ENERGY: float = 1.5
## So weit hinter der Front beginnt die Deckenbeleuchtung.
const _DARK_FRONT: float = 1.8

var _materials: BusMaterials
var _beam: SpotLight3D
var _cabin: Array[OmniLight3D] = []
var _reverse: SpotLight3D
## Einstiegsleuchten außen über den Türen.
var _entries: Array[SpotLight3D] = []


static func create(plans: Array[BodyPlan], model: BusModel) -> BusLights:
	var lights: BusLights = BusLights.new()
	lights._materials = model.materials
	var front: BodyPanel = plans[0].front
	# Beide Scheinwerfer überlagern sich nach wenigen Metern; ein gemeinsames Licht mit
	# der Lichtverteilung beider spart eine Schattenkarte.
	lights._beam = lights._spot(BeamPattern.HALF_ANGLE, 95.0, _BEAM_ENERGY)
	lights._beam.spot_angle_attenuation = 8.0
	lights._beam.spot_attenuation = 0.9
	lights._beam.position = front.point(front.at_x(0.0), 0.71, 0.08)
	lights._beam.light_projector = BeamPattern.shared()
	lights._beam.shadow_enabled = true
	lights._beam.shadow_caster_mask &= ~RenderLayers.DISTANT_SHADOW
	lights._beam.shadow_bias = 0.05
	model.bodies[0].add_child(lights._beam)
	var rear: BodyPlan = plans[-1]
	lights._reverse = lights._spot(55.0, 12.0, 3.0)
	lights._reverse.position = rear.rear.point(rear.rear.length * 0.5, 0.75, 0.05)
	lights._reverse.rotation_degrees = Vector3(-12.0, 180.0, 0.0)
	model.bodies[-1].add_child(lights._reverse)
	for index: int in plans.size():
		var segment: BusSpec.Segment = plans[index].segment
		# Über dem Fahrerplatz hängt keine Leuchte.
		var lit_from: float = segment.front + (_DARK_FRONT if index == 0 else 0.0)
		var count: int = maxi(1, roundi((segment.back - lit_from) / 4.0))
		for number: int in count:
			var lamp: OmniLight3D = OmniLight3D.new()
			lamp.light_color = _WARM
			lamp.light_energy = 0.55
			lamp.omni_range = 4.2
			lamp.light_specular = 0.2
			lamp.light_cull_mask = RenderLayers.INTERIOR | RenderLayers.CAB
			lamp.visible = false
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = 60.0
			var station: float = lerpf(lit_from, segment.back, (number + 0.5) / count)
			lamp.position = Vector3(0.0, plans[index].shape.roof - 0.4, plans[index].z(station))
			model.bodies[index].add_child(lamp)
			lights._cabin.append(lamp)
	lights._add_entries(plans, model)
	return lights


## Sie beleuchten den Bordstein vor der offenen Tür.
func _add_entries(plans: Array[BodyPlan], model: BusModel) -> void:
	const OUTSIDE: float = 0.06
	for door: BusSpec.Door in model.spec.doors:
		var section: int = model.spec.segment_of(door.station)
		var light: SpotLight3D = _spot(68.0, 5.0, _ENTRY_ENERGY)
		light.position = Vector3(BusSpec.WIDTH * 0.5 + OUTSIDE, door.top + 0.12, plans[section].z(door.station))
		light.rotation_degrees = Vector3(-72.0, -90.0, 0.0)
		light.distance_fade_enabled = true
		light.distance_fade_begin = 60.0
		model.bodies[section].add_child(light)
		_entries.append(light)


func _spot(angle: float, reach: float, energy: float) -> SpotLight3D:
	var light: SpotLight3D = SpotLight3D.new()
	light.spot_angle = angle
	light.spot_range = reach
	light.spot_angle_attenuation = 1.6
	light.spot_attenuation = 1.1
	light.light_energy = energy
	light.light_color = _WARM
	light.visible = false
	return light


## Abgestellter Bus in der Fahrzeugauswahl.
func show_parked(low_beam: bool, cabin_light: bool) -> void:
	_materials.set_glow(PartSet.HEADLIGHT, 9.0 if low_beam else 0.0)
	_materials.set_glow(PartSet.DAYLIGHT, 1.2 if low_beam else 0.0)
	_materials.set_glow(PartSet.TAIL, 1.1 if low_beam else 0.0)
	_materials.set_cabin_light(1.0 if cabin_light else 0.0)
	_beam.visible = low_beam
	_adapt_beam()
	for lamp: OmniLight3D in _cabin:
		lamp.visible = cabin_light


## Kontrollleuchten der Schalter; nachts gedimmt.
func _show_pilots(bus: Bus) -> void:
	var equipment: BusEquipment = bus.equipment
	var level: float = Atmosphere.screen_level()
	for door: int in equipment.door_opening.size():
		_materials.set_pilot(
			(BusMaterials.Pilot.DOOR_1 + door) as BusMaterials.Pilot, equipment.door_opening[door] > 0.0, level
		)
	var gear: Powertrain.Selector = bus.powertrain.selector
	_materials.set_pilot(BusMaterials.Pilot.ALL_DOORS, not equipment.are_doors_closed(), level)
	_materials.set_pilot(BusMaterials.Pilot.LOW_BEAM, equipment.low_beam, level)
	_materials.set_pilot(BusMaterials.Pilot.CABIN_LIGHT, equipment.cabin_light, level)
	_materials.set_pilot(BusMaterials.Pilot.WIPER, equipment.wipers.mode != WiperDrive.Mode.OFF, level)
	_materials.set_pilot(BusMaterials.Pilot.KNEEL, equipment.kneel_wanted, level)
	_materials.set_pilot(BusMaterials.Pilot.PARKING, bus.controls.parking_brake, level)
	_materials.set_pilot(BusMaterials.Pilot.STOP_BRAKE, bus.is_held_at_stop, level)
	_materials.set_pilot(BusMaterials.Pilot.DRIVE, gear == Powertrain.Selector.DRIVE, level)
	_materials.set_pilot(BusMaterials.Pilot.NEUTRAL, gear == Powertrain.Selector.NEUTRAL, level)
	_materials.set_pilot(BusMaterials.Pilot.REVERSE, gear == Powertrain.Selector.REVERSE, level)
	_materials.set_pilot(
		BusMaterials.Pilot.HAZARD,
		equipment.indicator == BusEquipment.Indicator.HAZARD and equipment.is_left_lit(), level
	)
	_materials.apply_pilots()


func _adapt_beam() -> void:
	_beam.light_energy = lerpf(
		_BEAM_ENERGY, _BEAM_ENERGY_AT_DAY, smoothstep(0.1, 0.5, Atmosphere.daylight())
	)


func show_state(bus: Bus) -> void:
	var equipment: BusEquipment = bus.equipment
	var is_reversing: bool = bus.powertrain.selector == Powertrain.Selector.REVERSE
	var is_braking: bool = bus.brake_pressure > 0.03 or bus.is_held_at_stop
	_materials.set_glow(PartSet.HEADLIGHT, 9.0 if equipment.low_beam else 0.0)
	_materials.set_glow(PartSet.DAYLIGHT, 1.2 if equipment.low_beam else 4.0)
	_materials.set_glow(PartSet.TAIL, 1.1 if equipment.low_beam else 0.0)
	_materials.set_glow(PartSet.BRAKE, 4.5 if is_braking else 0.0)
	_materials.set_glow(PartSet.REVERSE, 3.0 if is_reversing else 0.0)
	_materials.set_glow(PartSet.INDICATOR_LEFT, 5.0 if equipment.is_left_lit() else 0.0)
	_materials.set_glow(PartSet.INDICATOR_RIGHT, 5.0 if equipment.is_right_lit() else 0.0)
	_materials.set_glow(PartSet.BUTTON, 0.4)
	_show_pilots(bus)
	_materials.set_cabin_light(1.0 if equipment.cabin_light else 0.0)
	_beam.visible = equipment.low_beam
	_adapt_beam()
	for lamp: OmniLight3D in _cabin:
		lamp.visible = equipment.cabin_light
	for door: int in _entries.size():
		_entries[door].visible = equipment.cabin_light and equipment.door_opening[door] > 0.0
		_entries[door].light_energy = _ENTRY_ENERGY * minf(equipment.door_opening[door] * 3.0, 1.0)
	_reverse.visible = is_reversing and equipment.low_beam
