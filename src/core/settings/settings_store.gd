class_name SettingsStore
extends RefCounted
## Typgeprüfter Einstellungsspeicher mit Datei-Persistenz.
##
## Schlüssel haben die Form [code]bereich/name[/code]. Unbekannte Schlüssel in der
## Datei bleiben beim Speichern erhalten, damit ein Versionswechsel nichts verliert.

signal value_changed(key: StringName, value: Variant)

const FORMAT_VERSION: int = 1
const _META_SECTION: String = "meta"

var _definitions: Dictionary[StringName, SettingDefinition] = {}
var _values: Dictionary[StringName, Variant] = {}
var _file: ConfigFile = ConfigFile.new()


func define(definition: SettingDefinition) -> void:
	assert(not _definitions.has(definition.key), "Doppelte Einstellung: %s" % definition.key)
	assert(definition.key.get_slice_count("/") == 2, "Schlüssel muss bereich/name sein.")
	_definitions[definition.key] = definition
	_values[definition.key] = definition.default_value


func has(key: StringName) -> bool:
	return _definitions.has(key)


func definition_of(key: StringName) -> SettingDefinition:
	return _definitions[key]


func definitions() -> Array[SettingDefinition]:
	return _definitions.values()


func value_of(key: StringName) -> Variant:
	assert(_values.has(key), "Unbekannte Einstellung: %s" % key)
	return _values[key]


## Setzt einen Wert. Gibt [code]true[/code] zurück, wenn er sich dadurch geändert hat.
func change(key: StringName, value: Variant) -> bool:
	if not _definitions.has(key):
		GameLog.error("Settings", "Unbekannte Einstellung: %s" % key)
		return false
	var definition: SettingDefinition = _definitions[key]
	if not definition.accepts(value):
		GameLog.error("Settings", "Falscher Typ für %s: %s" % [key, value])
		return false
	var clean: Variant = definition.sanitize(value)
	if _values[key] == clean:
		return false
	_values[key] = clean
	value_changed.emit(key, clean)
	return true


func reset_all() -> void:
	for key: StringName in _definitions:
		change(key, _definitions[key].default_value)


## Lädt Werte aus [param path]. Eine fehlende Datei ist kein Fehler.
## Eine beschädigte Datei wird als [code].defekt[/code] gesichert.
func load_from(path: String) -> Error:
	if not FileAccess.file_exists(path):
		return OK
	var loaded: ConfigFile = ConfigFile.new()
	var result: Error = loaded.load(path)
	if result != OK:
		DirAccess.rename_absolute(path, path + ".defekt")
		return result
	_file = loaded
	for key: StringName in _definitions:
		var section: String = key.get_slice("/", 0)
		var entry: String = key.get_slice("/", 1)
		if _file.has_section_key(section, entry):
			change(key, _definitions[key].sanitize(_file.get_value(section, entry)))
	return OK


## Speichert über eine Zwischendatei, damit ein Absturz nie eine halbe Datei hinterlässt.
func save_to(path: String) -> Error:
	_file.set_value(_META_SECTION, "format", FORMAT_VERSION)
	for key: StringName in _values:
		_file.set_value(key.get_slice("/", 0), key.get_slice("/", 1), _values[key])
	var temporary: String = path + ".tmp"
	var result: Error = _file.save(temporary)
	if result != OK:
		return result
	return DirAccess.rename_absolute(temporary, path)
