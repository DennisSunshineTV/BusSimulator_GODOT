extends TestCase

const _PATH: String = "user://test_settings.cfg"


func _exit_tree() -> void:
	for suffix: String in ["", ".tmp", ".defekt"] as Array[String]:
		if FileAccess.file_exists(_PATH + suffix):
			DirAccess.remove_absolute(_PATH + suffix)


func _create_store() -> SettingsStore:
	var store: SettingsStore = SettingsStore.new()
	store.define(SettingDefinition.boolean(&"a/flag", "Schalter", true))
	store.define(SettingDefinition.integer(&"a/count", "Anzahl", 5, 0, 10))
	store.define(SettingDefinition.decimal(&"b/level", "Pegel", 0.5, 0.0, 1.0, 0.05))
	store.define(SettingDefinition.choice(&"b/mode", "Modus", 1, ["x", "y", "z"]))
	return store


func test_values_are_clamped_and_snapped() -> void:
	var store: SettingsStore = _create_store()
	store.change(&"a/count", 99)
	check_equal(store.value_of(&"a/count"), 10, "Obergrenze")
	store.change(&"b/level", 0.33)
	var level: float = store.value_of(&"b/level")
	check_near(level, 0.35, 0.0001, "Rasterung")
	store.change(&"b/mode", 7)
	check_equal(store.value_of(&"b/mode"), 1, "Unbekannte Auswahl ergibt Standard")
	check(not SettingDefinition.decimal(&"c/n", "", 0, 0, 1, 0).accepts(NAN), "NaN abgelehnt")


func test_signal_only_on_real_change() -> void:
	var store: SettingsStore = _create_store()
	var received: Array[StringName] = []
	store.value_changed.connect(
		func(key: StringName, _value: Variant) -> void: received.append(key)
	)
	store.change(&"a/count", 5)
	store.change(&"a/count", 6)
	store.change(&"a/count", 6)
	check_equal(received.size(), 1, "Anzahl Signale")


func test_round_trip() -> void:
	var store: SettingsStore = _create_store()
	store.change(&"a/flag", false)
	store.change(&"b/level", 0.8)
	check_equal(store.save_to(_PATH), OK, "Speichern")
	var other: SettingsStore = _create_store()
	check_equal(other.load_from(_PATH), OK, "Laden")
	check_equal(other.value_of(&"a/flag"), false, "Schalter")
	var level: float = other.value_of(&"b/level")
	check_near(level, 0.8, 0.0001, "Pegel")


func test_invalid_file_content_falls_back_to_defaults() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value("a", "flag", "kein bool")
	file.set_value("a", "count", -50)
	file.set_value("zukunft", "neu", 42)
	file.save(_PATH)
	var store: SettingsStore = _create_store()
	store.load_from(_PATH)
	check_equal(store.value_of(&"a/flag"), true, "Falscher Typ ergibt Standard")
	check_equal(store.value_of(&"a/count"), 0, "Wert begrenzt")
	store.save_to(_PATH)
	var saved: ConfigFile = ConfigFile.new()
	saved.load(_PATH)
	check_equal(saved.get_value("zukunft", "neu", 0), 42, "Unbekannter Schlüssel bleibt erhalten")


func test_all_game_settings_have_valid_defaults() -> void:
	for definition: SettingDefinition in SettingKeys.create_definitions():
		check(definition.accepts(definition.default_value), "Typ von %s" % definition.key)
		check_equal(
			definition.sanitize(definition.default_value),
			definition.default_value,
			"Standardwert von %s" % definition.key
		)
