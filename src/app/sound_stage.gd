class_name SoundStage
extends Node
## Ton des ganzen Programms: Mischpult, Ein- und Ausblenden der Welt, Klicken der Schaltflächen.

const _FADE_SECONDS: float = 1.2

var _level: float = 0.0
var _press: AudioStreamPlayer
var _hover: AudioStreamPlayer


func _init() -> void:
	name = "SoundStage"
	# Auch im Pausenmenü klicken Schaltflächen.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	SoundMixer.setup()
	SoundMixer.set_world_level(0.0)
	_press = _add_player(SoundLibrary.PRESS, -8.0)
	_hover = _add_player(SoundLibrary.HOVER, -18.0)
	get_tree().node_added.connect(_on_node_added)


func _add_player(id: StringName, volume_db: float) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = SoundLibrary.stream(id)
	player.bus = SoundMixer.INTERFACE
	player.volume_db = volume_db
	add_child(player)
	return player


func _process(delta: float) -> void:
	var wanted: float = 0.0 if SceneLoader.is_loading else 1.0
	if _level != wanted:
		_level = move_toward(_level, wanted, delta / _FADE_SECONDS)
		SoundMixer.set_world_level(_level)


func _on_node_added(node: Node) -> void:
	var button: BaseButton = node as BaseButton
	if button == null or button.pressed.is_connected(_on_pressed):
		return
	button.pressed.connect(_on_pressed)
	button.mouse_entered.connect(_on_entered.bind(button))


func _on_pressed() -> void:
	_press.play()


func _on_entered(button: BaseButton) -> void:
	if not button.disabled:
		_hover.play()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		SoundMixer.set_focused(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		SoundMixer.set_focused(true)
