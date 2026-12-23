extends TestCase


func test_frame_statistics() -> void:
	var statistics: FrameStatistics = FrameStatistics.new(100)
	for value: int in range(1, 101):
		statistics.add(value)
	check_near(statistics.average(), 50.5, 0.001, "Durchschnitt")
	check_near(statistics.percentile(0.99), 99.0, 0.001, "99. Perzentil")
	statistics.add(1000.0)
	check_equal(statistics.count(), 100, "Kapazität bleibt begrenzt")
	var ordered: PackedFloat32Array = statistics.chronological()
	check_near(ordered[0], 2.0, 0.001, "Ältester Wert wurde verdrängt")
	check_near(ordered[99], 1000.0, 0.001, "Neuester Wert steht am Ende")


func test_empty_statistics() -> void:
	var statistics: FrameStatistics = FrameStatistics.new(4)
	check_equal(statistics.average(), 0.0, "Durchschnitt")
	check_equal(FrameStatistics.to_fps(0.0), 0.0, "Keine Division durch null")


func test_launch_options() -> void:
	var options: LaunchOptions = LaunchOptions.parse(["--benchmark", "--benchmark-seconds=2.5"])
	check(options.benchmark and options.is_automated(), "Benchmark erkannt")
	check_near(options.benchmark_seconds, 2.5, 0.001, "Dauer")
	check_equal(LaunchOptions.parse(["--quality=ultra"]).quality, "ULTRA", "Qualität")
	check(not LaunchOptions.parse([]).is_automated(), "Normaler Start")


func test_input_actions_are_registered() -> void:
	for action: StringName in [
		InputActions.CAMERA_FORWARD, InputActions.TOGGLE_OVERLAY, InputActions.TOGGLE_FULLSCREEN
	] as Array[StringName]:
		check(InputMap.has_action(action), "Aktion %s" % action)
		check_equal(InputMap.action_get_events(action).size(), 1, "Belegung %s" % action)
	InputActions.register_defaults()
	check_equal(
		InputMap.action_get_events(InputActions.CAMERA_FORWARD).size(), 1, "Keine Dopplung"
	)
