extends Node
## Führt Tests aus und beendet das Programm mit 0 (bestanden) oder 1.
##
## Aufruf: [code]godot --headless --path . res://tests/test_runner.tscn -- --tests[/code]
## Mit [code]--suite=unit[/code] oder [code]--suite=integration[/code] läuft nur ein Teil.
## Die Fahrtests ([code]driving[/code]) laufen mit [code]--fixed-fps 20[/code] so schnell wie möglich.
## Die Gruppe [code]rendering[/code] braucht eine Grafikkarte und läuft ohne [code]--headless[/code].

const _SUITES: PackedStringArray = ["unit", "integration", "driving"]
const _GRAPHICS_SUITE: String = "rendering"

var _total: int = 0
var _failed: int = 0
var _errors: ErrorCollector = ErrorCollector.new()


func _ready() -> void:
	var started: int = Time.get_ticks_msec()
	OS.add_logger(_errors)
	var selected: String = LaunchOptions.current().suite
	for suite: String in _SUITES:
		if selected.is_empty() or selected == suite:
			await _run_suite("res://tests/%s" % suite)
	if selected == _GRAPHICS_SUITE or (selected.is_empty() and DisplayServer.get_name() != "headless"):
		await _run_suite("res://tests/%s" % _GRAPHICS_SUITE)
	if _total == 0:
		printerr("Keine Tests gefunden (Suite: '%s')." % selected)
	print("\n%d Tests, %d fehlgeschlagen, %d ms" % [
		_total, _failed, Time.get_ticks_msec() - started
	])
	OS.remove_logger(_errors)
	get_tree().quit(0 if _failed == 0 and _total > 0 else 1)


func _run_suite(directory: String) -> void:
	for file_name: String in DirAccess.get_files_at(directory):
		if (
			file_name.begins_with("test_") and file_name.ends_with(".gd")
			and (LaunchOptions.current().only.is_empty() or LaunchOptions.current().only in file_name)
		):
			await _run_file(directory.path_join(file_name))


func _run_file(path: String) -> void:
	print("\n%s" % path.trim_prefix("res://tests/"))
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		_report(false, "lässt sich nicht laden", [])
		return
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		if not method_name.begins_with("test_"):
			continue
		var test: TestCase = script.new()
		add_child(test)
		await Callable(test, method_name).call()
		# Ein Laufzeitfehler bricht die Methode ab, bevor sie etwas prüft.
		if test.checks == 0:
			test.failures.append("keine Prüfung ausgeführt")
		test.failures.append_array(_errors.take())
		_report(test.failures.is_empty(), method_name, test.failures)
		test.queue_free()
		await get_tree().process_frame


func _report(passed: bool, test_name: String, failures: PackedStringArray) -> void:
	_total += 1
	if not passed:
		_failed += 1
	print("  %s  %s" % ["ok    " if passed else "FEHLER", test_name])
	for failure: String in failures:
		print("            %s" % failure)
