class_name Announcer
extends Node
## Haltestellenansage: Gong und gesprochener Text zur rechten Zeit.

signal announced(text: String)

const SOUNDS: Array[StringName] = [SoundLibrary.GONG]
## So weit vor dem Halt wird er angesagt; liegt er näher, gleich nach der Abfahrt.
const _AHEAD: float = 450.0
const _AFTER_DEPARTURE: float = 35.0
const _WELCOME_DELAY: float = 2.5
const _GONG_SECONDS: float = 1.5
## Weiter weg vom Bus ist die Durchsage nicht mehr zu hören.
const _HEARING_DISTANCE: float = 30.0

var _bus: Bus
var _service: LineService
var _gong: SoundSource
var _announced: int = 0
var _has_welcomed: bool = false
var _has_parted: bool = false
var _wait: float = 0.0
## Text, der nach dem Gong gesprochen wird.
var _text: String = ""


static func create(bus: Bus) -> Announcer:
	var announcer: Announcer = Announcer.new()
	announcer.name = "Announcer"
	announcer._bus = bus
	announcer._gong = SoundSource.create(
		bus.sections[0], Vector3(0.0, 2.2, 0.0), SoundLibrary.GONG, SoundMixer.VOICES, 5.0
	)
	return announcer


func follow(service: LineService) -> void:
	_service = service
	_announced = 0
	_has_welcomed = false
	_has_parted = false
	_wait = _WELCOME_DELAY
	_text = ""
	Speech.stop()
	service.stop_reached.connect(_on_stop_reached)


static func welcome(route: LineRoute) -> String:
	var line: String = "Linie %s" % route.line if route.line.is_valid_int() else route.line
	return "%s nach %s." % [line, route.destination]


static func next_stop(route: LineRoute, index: int) -> String:
	var stop: LineStop = route.stops[index]
	# Den Ort nennt die Ansage nur, wenn er wechselt.
	var is_new: bool = index == 0 or route.stops[index - 1].village != stop.village
	var text: String = "Nächster Halt: %s." % (stop.full_name() if is_new else stop.name)
	if index == route.stops.size() - 1:
		text += " Dieser Bus endet dort."
	return text


func _process(delta: float) -> void:
	if _service == null or SceneLoader.is_loading or _bus.is_frozen():
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0 and not _text.is_empty():
			_speak()
		return
	if not _has_welcomed:
		_has_welcomed = true
		if _service.next == 0:
			_announce(welcome(_service.route))
	elif _is_due():
		_announced = _service.next
		_announce(next_stop(_service.route, _announced))


func _is_due() -> bool:
	if _service.phase != LineService.Phase.DRIVING or _service.next <= _announced or _service.is_off_route():
		return false
	var since: float = _service.progress - _service.route.stops[_service.next - 1].distance
	return since > _AFTER_DEPARTURE and _service.distance_to_stop() < _AHEAD


func _on_stop_reached(index: int) -> void:
	if _service.trip.is_last(index) and not _has_parted:
		_has_parted = true
		_announce("Endstation. Bitte alle aussteigen. Auf Wiedersehen!")


func _announce(text: String) -> void:
	if not Settings.get_bool(SettingKeys.ANNOUNCEMENTS):
		return
	announced.emit(text)
	_gong.strike(0.5)
	_text = text
	_wait = _GONG_SECONDS


func _speak() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var is_near: bool = (
		camera != null and camera.global_position.distance_to(_gong.global_position) < _HEARING_DISTANCE
	)
	if is_near:
		Speech.say(_text, SoundMixer.speech_level() * 1.4)
	_text = ""


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED:
			Speech.pause(true)
		NOTIFICATION_UNPAUSED:
			Speech.pause(false)
		NOTIFICATION_EXIT_TREE:
			Speech.stop()
