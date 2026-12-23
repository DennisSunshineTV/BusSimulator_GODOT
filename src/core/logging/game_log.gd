class_name GameLog
extends RefCounted
## Einheitliche Protokollausgabe mit Zeitstempel, Stufe und Modulname.
##
## Warnungen und Fehler laufen zusätzlich über [method push_warning] und
## [method push_error], damit sie im Editor-Debugger erscheinen.

enum Level { DEBUG, INFO, WARNING, ERROR }

const _LEVEL_NAMES: PackedStringArray = ["DEBUG", "INFO", "WARN", "FEHLER"]

static var minimum_level: Level = Level.DEBUG if OS.is_debug_build() else Level.INFO


static func debug(module: String, message: String) -> void:
	_write(Level.DEBUG, module, message)


static func info(module: String, message: String) -> void:
	_write(Level.INFO, module, message)


static func warning(module: String, message: String) -> void:
	_write(Level.WARNING, module, message)
	push_warning("[%s] %s" % [module, message])


static func error(module: String, message: String) -> void:
	_write(Level.ERROR, module, message)
	push_error("[%s] %s" % [module, message])


static func _write(level: Level, module: String, message: String) -> void:
	if level < minimum_level:
		return
	var seconds: float = Time.get_ticks_msec() / 1000.0
	print("%9.3f  %-6s  %-12s  %s" % [seconds, _LEVEL_NAMES[level], module, message])
