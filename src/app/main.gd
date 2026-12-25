class_name Main
extends Node
## Wurzel der Anwendung: startet das Spiel und bleibt über alle Szenenwechsel bestehen.

const _SCENES: Dictionary[String, String] = {
	"menu": "res://src/menu/main_menu.tscn",
	"world": "res://src/world/game_world.tscn",
	"lookdev": "res://src/debug/lookdev/lookdev_stage.tscn",
}

@onready var _scene_host: Node = $SceneHost
@onready var _loading_screen: LoadingScreen = $LoadingScreen


func _ready() -> void:
	GameLog.info("Start", "Version %s" % ProjectSettings.get_setting("application/config/version"))
	add_child(SoundStage.new())
	SceneLoader.setup(_scene_host, _loading_screen)
	var options: LaunchOptions = LaunchOptions.current()
	if options.is_automated() and Graphics.Quality.has(options.quality):
		var level: Graphics.Quality = Graphics.Quality[options.quality]
		Graphics.select_quality(level)
	GameSession.apply(options)
	var wanted: String = options.scene
	if not _SCENES.has(wanted):
		wanted = "world" if options.is_automated() or GameSession.is_driving else "menu"
	var scene: GameScene = await SceneLoader.change_scene(_SCENES[wanted])
	if options.benchmark or options.capture_views:
		var succeeded: bool = scene != null and await _run_automation(scene, options)
		# Erst im nächsten Bild beenden, damit laufende Coroutinen und die
		# aktuelle Bildausgabe vorher abgeschlossen sind.
		await get_tree().process_frame
		get_tree().quit(0 if succeeded else 1)


func _unhandled_input(event: InputEvent) -> void:
	if InputActions.is_triggered(event, InputActions.SCREENSHOT):
		Screenshot.capture(get_viewport())
	elif InputActions.is_triggered(event, InputActions.NEXT_PROFILE):
		Graphics.select_next_quality()


func _run_automation(scene: GameScene, options: LaunchOptions) -> bool:
	# Messungen und Aufnahmen erst ohne Ladebildschirm im Bild.
	await _loading_screen.closed
	scene.set_process(false)
	if options.capture_views:
		var capture: ViewCapture = ViewCapture.new()
		add_child(capture)
		return await capture.run(scene, options.views)
	var benchmark: Benchmark = Benchmark.new(scene)
	add_child(benchmark)
	return await benchmark.run(options.benchmark_seconds)
