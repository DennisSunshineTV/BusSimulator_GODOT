class_name Benchmark
extends Node
## Misst alle Grafikprofile entlang derselben Kamerafahrt.
##
## Aufruf: [code]godot --path . -- --benchmark [--benchmark-seconds=8][/code]

const RESULT_PATH: String = "user://benchmark.json"
const _WARMUP_SECONDS: float = 1.5
const _MIB: float = 1048576.0
const _MAX_SAMPLES: int = 200000

var _camera: Camera3D
var _path: Curve3D
var _target: Vector3


func _init(camera: Camera3D, path: Curve3D, target: Vector3) -> void:
	_camera = camera
	_path = path
	_target = target


## Führt die Messung durch und gibt zurück, ob das Ergebnis gespeichert wurde.
func run(seconds: float) -> bool:
	Settings.change(SettingKeys.VSYNC, 0)
	Settings.change(SettingKeys.FPS_LIMIT, 0)
	var viewport: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var results: Array[Dictionary] = []
	for level: int in Graphics.Quality.size():
		Graphics.select_quality(level as Graphics.Quality)
		results.append(await _measure_profile(viewport, seconds))
	RenderingServer.viewport_set_measure_render_time(viewport, false)
	return _save(results)


func _measure_profile(viewport: RID, seconds: float) -> Dictionary:
	await _fly(_WARMUP_SECONDS, viewport, null, null)
	var frames: FrameStatistics = FrameStatistics.new(_MAX_SAMPLES)
	var gpu: FrameStatistics = FrameStatistics.new(_MAX_SAMPLES)
	await _fly(seconds, viewport, frames, gpu)
	var draw_calls: int = roundi(
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	)
	var memory: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / _MIB
	var result: Dictionary = {
		"profil": Graphics.profile.display_name,
		"fps": snappedf(FrameStatistics.to_fps(frames.average()), 0.1),
		"fps_1_prozent_low": snappedf(FrameStatistics.to_fps(frames.percentile(0.99)), 0.1),
		"gpu_ms": snappedf(gpu.average(), 0.01),
		"zeichenaufrufe": draw_calls,
		"vram_mib": roundi(memory),
	}
	GameLog.info("Benchmark", JSON.stringify(result, "", false))
	return result


func _fly(
	seconds: float, viewport: RID, frames: FrameStatistics, gpu: FrameStatistics
) -> void:
	var started: int = Time.get_ticks_usec()
	var previous: int = started
	var elapsed: float = 0.0
	while elapsed < seconds:
		_place_camera(elapsed / seconds)
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		if frames != null:
			frames.add((now - previous) / 1000.0)
			gpu.add(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		previous = now
		elapsed = (now - started) / 1000000.0


func _place_camera(fraction: float) -> void:
	var point: Vector3 = _path.sample_baked(fraction * _path.get_baked_length(), true)
	_camera.look_at_from_position(point, _target)


func _save(results: Array[Dictionary]) -> bool:
	var report: Dictionary = {
		"version": ProjectSettings.get_setting("application/config/version"),
		"grafikkarte": RenderingServer.get_video_adapter_name(),
		"aufloesung": "%d x %d" % [get_window().size.x, get_window().size.y],
		"profile": results,
	}
	var file: FileAccess = FileAccess.open(RESULT_PATH, FileAccess.WRITE)
	if file == null:
		GameLog.error("Benchmark", "Ergebnis konnte nicht gespeichert werden.")
		return false
	file.store_string(JSON.stringify(report, "\t", false))
	GameLog.info("Benchmark", ProjectSettings.globalize_path(RESULT_PATH))
	return true
