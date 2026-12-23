class_name ErrorCollector
extends Logger
## Sammelt Laufzeitfehler während eines Tests. Ein Skriptfehler bricht nur die
## Testmethode ab; ohne diese Prüfung würde der Test als bestanden gelten.

var _mutex: Mutex = Mutex.new()
var _errors: PackedStringArray = []


func take() -> PackedStringArray:
	_mutex.lock()
	var result: PackedStringArray = _errors.duplicate()
	_errors.clear()
	_mutex.unlock()
	return result


func _log_error(
	_function: String, file: String, line: int, code: String, rationale: String,
	_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]
) -> void:
	if error_type != ERROR_TYPE_SCRIPT and error_type != ERROR_TYPE_SHADER:
		return
	_mutex.lock()
	_errors.append("%s (%s:%d)" % [code if rationale.is_empty() else rationale, file, line])
	_mutex.unlock()
