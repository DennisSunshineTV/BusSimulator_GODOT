class_name HintBar
extends PanelContainer
## Nennt im Stand mit Tasten, was der Abfahrt noch im Weg steht.

const _SECONDS: float = 0.15

var _bus: Bus
var _service: LineService
var _line: HBoxContainer = HBoxContainer.new()
var _step: KeyCap = KeyCap.create("", [])
var _help: KeyCap = KeyCap.create("Hilfe", [InputActions.HELP])
var _age: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiStyle.flat(UiStyle.PANEL, 12, 12.0))
	_line.add_theme_constant_override("separation", 28)
	add_child(_line)
	_line.add_child(_step)
	_line.add_child(_help)
	visible = false


func setup(bus: Bus) -> void:
	_bus = bus


func show_service(service: LineService) -> void:
	_service = service


func _process(delta: float) -> void:
	_age += delta
	if _bus == null or _age < _SECONDS:
		return
	_age = 0.0
	var step: Step = next_step(_bus, _service)
	visible = step != null and Settings.get_bool(SettingKeys.HINTS)
	if step != null:
		_step.show_actions(step.text, step.actions)
		_help.show_actions("Hilfe", [InputActions.HELP])


class Step:
	extends RefCounted
	var text: String
	var actions: Array[StringName] = []

	static func create(p_text: String, action: StringName) -> Step:
		var step: Step = Step.new()
		step.text = p_text
		step.actions = [action]
		return step


## Der nächste Handgriff oder [code]null[/code], wenn gerade nichts zu tun ist.
static func next_step(bus: Bus, service: LineService) -> Step:
	const STANDING_KMH: float = 3.0
	if bus.speed_kmh() > STANDING_KMH:
		return null
	var is_open: bool = not bus.equipment.are_doors_closed()
	if service != null and service.phase != LineService.Phase.FINISHED and service.is_standing_at(service.next):
		var is_served: bool = service.report.records[service.next].was_served()
		if not is_open and not is_served and service.is_stop_needed():
			return Step.create("Türen öffnen", InputActions.ALL_DOORS)
		var is_waiting: bool = service.trip.is_last(service.next) or service.delay() < 0.0
		if is_open and (not service.is_exchange_done or is_waiting):
			return null
	if is_open:
		return Step.create("Türen schließen", InputActions.ALL_DOORS)
	if bus.powertrain.selector == Powertrain.Selector.NEUTRAL:
		return Step.create("Fahrstufe einlegen", InputActions.GEAR_DRIVE)
	if bus.controls.parking_brake:
		return Step.create("Feststellbremse lösen", InputActions.PARKING_BRAKE)
	if bus.controls.stop_brake:
		return Step.create("Haltestellenbremse lösen", InputActions.STOP_BRAKE)
	return Step.create("Gas geben", InputActions.THROTTLE)
