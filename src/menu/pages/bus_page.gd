class_name BusPage
extends MenuPage
## Bus mit Beschreibung und Datenblatt.

var _cards: Dictionary[BusSpec.Id, BusCard] = {}
var _values: Dictionary[String, Label] = {}
var _description: Label


func _init() -> void:
	super("Bus", 520.0)
	var group: ButtonGroup = ButtonGroup.new()
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	add_child(list)
	for type: BusSpec in BusSpec.types():
		var card: BusCard = BusCard.new(BusSpec.versions_of(type.id))
		card.button_group = group
		card.chosen.connect(choose)
		list.add_child(card)
		_cards[type.id] = card
	_description = UiStyle.label("", 17)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_description)
	_add_data_sheet()


## Länge, Türen und Plätze in einer Zeile.
static func summary_of(spec: BusSpec) -> String:
	return "%s   ·   %d Türen   ·   %s" % [length_of(spec), spec.doors.size(), places_of(spec)]


static func length_of(spec: BusSpec) -> String:
	return _number(spec.length, 1) + " m"


static func places_of(spec: BusSpec) -> String:
	return "%d Plätze" % (spec.seats + spec.standing)


func _add_data_sheet() -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	add_child(grid)
	for caption: String in ["Plätze", "Antrieb", "Leistung", "Leergewicht", "Höchsttempo"]:
		grid.add_child(UiStyle.label(caption, 16, UiStyle.TEXT_MUTED))
		var value: Label = UiStyle.label("", 16)
		grid.add_child(value)
		_values[caption] = value


## Zahl in deutscher Schreibweise.
static func _number(value: float, digits: int) -> String:
	return String.num(value, digits).pad_decimals(digits).replace(".", ",")


func choose(which: BusSpec.Id) -> void:
	if which == GameSession.bus:
		return
	GameSession.bus = which
	refresh()
	changed.emit()


func refresh() -> void:
	var spec: BusSpec = BusSpec.create(GameSession.bus)
	_cards[spec.type].select(spec.id)
	_description.text = spec.description
	_values["Plätze"].text = "%d Sitzplätze" % spec.seats
	if spec.standing > 0:
		_values["Plätze"].text += ", %d Stehplätze" % spec.standing
	_values["Antrieb"].text = spec.drive_label
	_values["Leistung"].text = "%d kW (%d PS)" % [roundi(spec.power_kw), roundi(spec.power_kw * 1.36)]
	_values["Leergewicht"].text = _number(spec.total_mass() / 1000.0, 1) + " t"
	_values["Höchsttempo"].text = "%d km/h" % roundi(spec.top_speed_kmh)


func first_focus() -> Control:
	return _cards[BusSpec.create(GameSession.bus).type]
