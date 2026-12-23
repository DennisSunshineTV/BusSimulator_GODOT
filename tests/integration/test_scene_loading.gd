extends TestCase

const _STAGE: String = "res://src/debug/lookdev/lookdev_stage.tscn"

var _host: Node = Node.new()
var _screen: LoadingScreen = LoadingScreen.new()


func _ready() -> void:
	add_child(_host)
	add_child(_screen)
	SceneLoader.setup(_host, _screen)


func test_stage_loads_and_reloads() -> void:
	var stage: LookdevStage = await SceneLoader.change_scene(_STAGE) as LookdevStage
	check(stage != null, "Prüfstand geladen")
	if stage == null:
		return
	check(stage.get_child_count() > 40, "Inhalte erzeugt")
	check(not SceneLoader.is_loading, "Ladevorgang beendet")
	check_equal(Jobs.frame_budget_usec, Jobs.DEFAULT_BUDGET_USEC, "Budget zurückgesetzt")
	check_near(
		stage.create_camera_path().sample_baked(0.0).distance_to(
			stage.create_camera_path().sample_baked(100000.0)
		),
		0.0, 0.01, "Kamerafahrt ist geschlossen"
	)
	var orphans: int = roundi(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	await SceneLoader.change_scene(_STAGE)
	check_equal(_host.get_child_count(), 1, "Alte Szene entfernt")
	check(not is_instance_valid(stage), "Alte Szene freigegeben")
	check_equal(
		roundi(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		orphans, "Keine verwaisten Nodes"
	)


func test_environment_follows_profile() -> void:
	var stage: Node = await SceneLoader.change_scene(_STAGE)
	var world: WorldEnvironment = stage.get_node("EnvironmentRig/WorldEnvironment")
	var before: int = Settings.get_int(SettingKeys.GRAPHICS_PROFILE)
	Graphics.select_quality(Graphics.Quality.ULTRA)
	check(world.environment.sdfgi_enabled, "SDFGI auf Ultra")
	Graphics.select_quality(Graphics.Quality.LOW)
	check(not world.environment.sdfgi_enabled, "Kein SDFGI auf Niedrig")
	check(not world.environment.ssao_enabled, "Kein SSAO auf Niedrig")
	Settings.change(SettingKeys.GRAPHICS_PROFILE, before)
