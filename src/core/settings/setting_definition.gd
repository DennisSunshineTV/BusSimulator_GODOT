class_name SettingDefinition
extends RefCounted
## Beschreibt eine einzelne Einstellung: Schlüssel, Typ, Standardwert und Gültigkeit.
##
## Aus denselben Definitionen erzeugt später das Einstellungsmenü seine
## Bedienelemente. Deshalb gehören Anzeigename und Auswahltexte hierher.

enum Kind { BOOL, INT, FLOAT, CHOICE }

var key: StringName
var label: String
var kind: Kind
var default_value: Variant
var minimum: float = 0.0
var maximum: float = 0.0
var step: float = 0.0
var choices: PackedStringArray = []


static func boolean(p_key: StringName, p_label: String, p_default: bool) -> SettingDefinition:
	return _create(p_key, p_label, Kind.BOOL, p_default)


static func integer(
	p_key: StringName, p_label: String, p_default: int, p_minimum: int, p_maximum: int
) -> SettingDefinition:
	var definition: SettingDefinition = _create(p_key, p_label, Kind.INT, p_default)
	definition.minimum = p_minimum
	definition.maximum = p_maximum
	definition.step = 1.0
	return definition


static func decimal(
	p_key: StringName,
	p_label: String,
	p_default: float,
	p_minimum: float,
	p_maximum: float,
	p_step: float
) -> SettingDefinition:
	var definition: SettingDefinition = _create(p_key, p_label, Kind.FLOAT, p_default)
	definition.minimum = p_minimum
	definition.maximum = p_maximum
	definition.step = p_step
	return definition


## Auswahl aus einer festen Liste; gespeichert wird der Index.
static func choice(
	p_key: StringName, p_label: String, p_default: int, p_choices: PackedStringArray
) -> SettingDefinition:
	var definition: SettingDefinition = _create(p_key, p_label, Kind.CHOICE, p_default)
	definition.choices = p_choices
	definition.maximum = p_choices.size() - 1.0
	definition.step = 1.0
	return definition


## Ob [param value] grundsätzlich als Wert dieser Einstellung taugt.
func accepts(value: Variant) -> bool:
	match kind:
		Kind.BOOL:
			return value is bool
		Kind.FLOAT:
			if value is float:
				var number: float = value
				return is_finite(number)
			return value is int
		_:
			return value is int


## Bringt einen akzeptierten Wert in den gültigen Bereich.
## Ungültige Typen und unbekannte Auswahlindizes ergeben den Standardwert.
func sanitize(value: Variant) -> Variant:
	if not accepts(value):
		return default_value
	match kind:
		Kind.INT:
			var whole: int = value
			return clampi(whole, int(minimum), int(maximum))
		Kind.FLOAT:
			var number: float = value
			return clampf(snappedf(number, step) if step > 0.0 else number, minimum, maximum)
		Kind.CHOICE:
			var index: int = value
			return index if index >= 0 and index < choices.size() else default_value
		_:
			return value


static func _create(
	p_key: StringName, p_label: String, p_kind: Kind, p_default: Variant
) -> SettingDefinition:
	var definition: SettingDefinition = SettingDefinition.new()
	definition.key = p_key
	definition.label = p_label
	definition.kind = p_kind
	definition.default_value = p_default
	return definition
