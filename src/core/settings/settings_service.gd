extends Node
## Autoload [code]Settings[/code]: globaler, typisierter Zugriff auf die Einstellungen.

signal changed(key: StringName, value: Variant)

const FILE_PATH: String = "user://settings.cfg"
const _SAVE_DELAY_SECONDS: float = 0.75

## Aus: Änderungen gelten nur für diese Sitzung (Tests, Benchmark).
var persistent: bool = true

var _store: SettingsStore = SettingsStore.new()
var _save_timer: Timer = Timer.new()


func _init() -> void:
	for definition: SettingDefinition in SettingKeys.create_definitions():
		_store.define(definition)
	persistent = not LaunchOptions.current().is_automated()
	if persistent:
		var result: Error = _store.load_from(FILE_PATH)
		if result != OK:
			GameLog.warning(
				"Settings", "Datei unlesbar (%s), nutze Standardwerte." % error_string(result)
			)
	_store.value_changed.connect(_on_value_changed)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer.one_shot = true
	_save_timer.wait_time = _SAVE_DELAY_SECONDS
	_save_timer.timeout.connect(save)
	add_child(_save_timer)


func _exit_tree() -> void:
	if not _save_timer.is_stopped():
		save()


func get_bool(key: StringName) -> bool:
	return _store.value_of(key)


func get_int(key: StringName) -> int:
	return _store.value_of(key)


func get_float(key: StringName) -> float:
	return _store.value_of(key)


func get_text(key: StringName) -> String:
	return _store.value_of(key)


func definition_of(key: StringName) -> SettingDefinition:
	return _store.definition_of(key)


func change(key: StringName, value: Variant) -> void:
	_store.change(key, value)


func reset_all() -> void:
	_store.reset_all()


func reset(keys: Array[StringName]) -> void:
	for key: StringName in keys:
		_store.change(key, _store.definition_of(key).default_value)


func definitions() -> Array[SettingDefinition]:
	return _store.definitions()


func save() -> void:
	_save_timer.stop()
	if not persistent:
		return
	var result: Error = _store.save_to(FILE_PATH)
	if result != OK:
		GameLog.error("Settings", "Speichern fehlgeschlagen: %s" % error_string(result))


func _on_value_changed(key: StringName, value: Variant) -> void:
	changed.emit(key, value)
	if persistent and _save_timer.is_inside_tree():
		_save_timer.start()
