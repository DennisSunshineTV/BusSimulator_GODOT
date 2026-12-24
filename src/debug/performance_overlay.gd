class_name PerformanceOverlay
extends CanvasLayer
## Leistungsanzeige (F3): Bildzeiten, CPU/GPU-Last, Zeichenaufrufe und Speicher.

const _HISTORY: int = 240
const _REFRESH_SECONDS: float = 0.25
const _MIB: float = 1048576.0

var _statistics: FrameStatistics = FrameStatistics.new(_HISTORY)
var _headline: Label
var _details: Label
var _graph: FrameGraph = FrameGraph.new()
var _last_ticks: int = 0
var _refresh_countdown: float = 0.0


func _init() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(20.0, 20.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UiStyle.flat(UiStyle.PANEL, 8, 16.0))
	add_child(panel)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	_headline = UiStyle.label("", 22)
	column.add_child(_headline)
	_graph.custom_minimum_size = Vector2(340.0, 60.0)
	column.add_child(_graph)
	_details = UiStyle.label("", 15, UiStyle.TEXT_MUTED)
	column.add_child(_details)
	set_active(LaunchOptions.current().overlay)


func _unhandled_input(event: InputEvent) -> void:
	if InputActions.is_triggered(event, InputActions.TOGGLE_OVERLAY):
		set_active(not visible)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _last_ticks > 0:
		_statistics.add((now - _last_ticks) / 1000.0)
	_last_ticks = now
	_refresh_countdown -= delta
	if _refresh_countdown <= 0.0:
		_refresh_countdown = _REFRESH_SECONDS
		_refresh()


func set_active(active: bool) -> void:
	visible = active
	set_process(active)
	_statistics.clear()
	_last_ticks = 0
	# Die GPU-Zeitmessung kostet selbst etwas Leistung, daher nur bei Bedarf.
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), active)


func _refresh() -> void:
	var viewport: RID = get_viewport().get_viewport_rid()
	var average: float = _statistics.average()
	_headline.text = "%.0f FPS   %.2f ms" % [FrameStatistics.to_fps(average), average]
	_details.text = "\n".join([
		"1 %% Low: %.0f FPS" % FrameStatistics.to_fps(_statistics.percentile(0.99)),
		"CPU %.2f ms   GPU %.2f ms   Physik %.2f ms" % [
			RenderingServer.viewport_get_measured_render_time_cpu(viewport)
			+ RenderingServer.get_frame_setup_time_cpu(),
			RenderingServer.viewport_get_measured_render_time_gpu(viewport),
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		],
		"Zeichenaufrufe %d   Dreiecke %.2f Mio." % [
			roundi(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0,
		],
		"VRAM %.0f MiB   RAM %.0f MiB   Nodes %d" % [
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / _MIB,
			Performance.get_monitor(Performance.MEMORY_STATIC) / _MIB,
			roundi(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		],
		"Profil %s   Aufträge %d" % [Graphics.profile.display_name, Jobs.pending_count()],
	])
	_graph.show_values(_statistics.chronological())
