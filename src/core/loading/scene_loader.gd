extends Node
## Autoload [code]SceneLoader[/code]: lädt Hauptszenen im Hintergrund.

signal scene_ready(scene: GameScene)
signal scene_failed(path: String)

## Anteil des Ladebalkens für das Lesen der Szenendatei; der Rest gehört prepare().
const _FILE_SHARE: float = 0.15
## Bilder, die unter dem Ladebildschirm gerendert werden, damit Shader-Pipelines
## kompiliert sind, bevor der Spieler die Szene sieht.
const _WARMUP_FRAMES: int = 12

var current_scene: GameScene
var is_loading: bool = false

var _host: Node
var _loading_screen: LoadingScreen


## Legt fest, unter welchem Node Szenen eingehängt werden (vom App-Root aufgerufen).
func setup(host: Node, loading_screen: LoadingScreen) -> void:
	_host = host
	_loading_screen = loading_screen


## Wechselt zur Szene [param path]. Mit [code]await[/code] erhält man die fertige
## Szene oder [code]null[/code], wenn das Laden fehlschlug.
func change_scene(path: String) -> GameScene:
	assert(_host != null, "SceneLoader.setup() wurde nicht aufgerufen.")
	if is_loading:
		GameLog.error("Laden", "Es wird bereits eine Szene geladen, ignoriere %s" % path)
		return null
	is_loading = true
	var started: int = Time.get_ticks_msec()
	_loading_screen.open()
	Jobs.frame_budget_usec = Jobs.LOADING_BUDGET_USEC
	_release_current()

	var packed: PackedScene = await _load_packed(path)
	if packed == null:
		return _fail(path, "Datei konnte nicht geladen werden")
	var scene: GameScene = packed.instantiate() as GameScene
	if scene == null:
		return _fail(path, "Wurzel der Szene ist keine GameScene")

	_host.add_child(scene)
	var progress: LoadProgress = LoadProgress.new()
	progress.updated.connect(_on_progress)
	await scene.prepare(progress)
	_loading_screen.show_progress(1.0, "Grafik wird vorbereitet")
	for _frame: int in _WARMUP_FRAMES:
		await get_tree().process_frame

	current_scene = scene
	_finish_loading()
	GameLog.info("Laden", "%s bereit nach %d ms" % [path, Time.get_ticks_msec() - started])
	scene_ready.emit(scene)
	return scene


func _release_current() -> void:
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null


func _load_packed(path: String) -> PackedScene:
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	if ResourceLoader.load_threaded_request(path, "PackedScene", true) != OK:
		return null
	var state: Array[float] = []
	while true:
		match ResourceLoader.load_threaded_get_status(path, state):
			ResourceLoader.THREAD_LOAD_LOADED:
				return ResourceLoader.load_threaded_get(path) as PackedScene
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_loading_screen.show_progress(state[0] * _FILE_SHARE, "Szene wird geladen")
				await get_tree().process_frame
			_:
				return null
	return null


func _on_progress(fraction: float, text: String) -> void:
	_loading_screen.show_progress(lerpf(_FILE_SHARE, 1.0, fraction), text)


func _finish_loading() -> void:
	Jobs.frame_budget_usec = Jobs.DEFAULT_BUDGET_USEC
	is_loading = false
	_loading_screen.close()


func _fail(path: String, reason: String) -> GameScene:
	GameLog.error("Laden", "%s: %s" % [path, reason])
	Jobs.frame_budget_usec = Jobs.DEFAULT_BUDGET_USEC
	is_loading = false
	_loading_screen.show_error("Laden fehlgeschlagen: %s" % reason)
	scene_failed.emit(path)
	return null
