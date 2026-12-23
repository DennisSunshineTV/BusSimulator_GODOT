class_name Main
extends Node
## Wurzel der Anwendung: startet das Spiel und bleibt über alle Szenenwechsel bestehen.

const _START_SCENE: String = "res://src/debug/lookdev/lookdev_stage.tscn"

@onready var _scene_host: Node = $SceneHost
@onready var _loading_screen: LoadingScreen = $LoadingScreen


func _ready() -> void:
	GameLog.info("Start", "Version %s" % ProjectSettings.get_setting("application/config/version"))
	SceneLoader.setup(_scene_host, _loading_screen)
	var options: LaunchOptions = LaunchOptions.current()
	if options.is_automated() and Graphics.Quality.has(options.quality):
		var level: Graphics.Quality = Graphics.Quality[options.quality]
		Graphics.select_quality(level)
	var scene: GameScene = await SceneLoader.change_scene(_START_SCENE)
	if options.is_automated() and scene != null:
		# Messungen und Aufnahmen erst ohne Ladebildschirm im Bild.
		await _loading_screen.closed
	if options.benchmark:
		await _run_benchmark(scene as LookdevStage)
	elif options.capture_views:
		await _capture_views(scene as LookdevStage)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.SCREENSHOT):
		Screenshot.capture(get_viewport())
	elif event.is_action_pressed(InputActions.NEXT_PROFILE):
		Graphics.select_next_quality()


func _run_benchmark(stage: LookdevStage) -> void:
	var succeeded: bool = false
	if stage != null:
		stage.camera.set_process(false)
		var benchmark: Benchmark = Benchmark.new(
			stage.camera, stage.create_camera_path(), LookdevStage.CAMERA_TARGET
		)
		add_child(benchmark)
		succeeded = await benchmark.run(LaunchOptions.current().benchmark_seconds)
	await _quit(succeeded)


func _capture_views(stage: LookdevStage) -> void:
	var succeeded: bool = false
	if stage != null:
		var capture: ViewCapture = ViewCapture.new()
		add_child(capture)
		succeeded = await capture.run(stage)
	await _quit(succeeded)


## Beendet das Programm erst im nächsten Bild, damit laufende Coroutinen und die
## aktuelle Bildausgabe vorher abgeschlossen sind.
func _quit(succeeded: bool) -> void:
	await get_tree().process_frame
	get_tree().quit(0 if succeeded else 1)
