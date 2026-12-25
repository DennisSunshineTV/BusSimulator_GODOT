class_name BusPage
extends MenuPage
## Bus mit Beschreibung und Datenblatt.

var _cards: Array[ChoiceCard] = []
var _values: Dictionary[String, Label] = {}
var _description: Label


func _init() -> void:
	super("Bus", 470.0)
	var group: ButtonGroup = ButtonGroup.new()
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	add_child(list)
	for spec: BusSpec in BusSpec.all():
		var card: ChoiceCard = ChoiceCard.create("")
		card.button_group = group
		card.has_arrow = false
		card.custom_minimum_size.y = 80.0
		card.show_choice(spec.display_name, summary_of(spec))
		card.pressed.connect(choose.bind(spec.id))
		# Mit Gamepad und Pfeiltasten wechselt der Bus schon beim Durchgehen.
		card.focus_entered.connect(choose.bind(spec.id))
		list.add_child(card)
		_cards.append(card)
	_description = UiStyle.label("", 17)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_description)
	_add_data_sheet()


## Länge, Türen und Plätze in einer Zeile.
static func summary_of(spec: BusSpec) -> String:
	return "%s m   ·   %d Türen   ·   %d Plätze" % [
		_number(spec.length, 1), spec.doors.size(), spec.seats + spec.standing,
	]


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
	_cards[GameSession.bus].button_pressed = true
	var spec: BusSpec = BusSpec.create(GameSession.bus)
	_description.text = spec.description
	_values["Plätze"].text = "%d Sitzplätze" % spec.seats
	if spec.standing > 0:
		_values["Plätze"].text += ", %d Stehplätze" % spec.standing
	_values["Antrieb"].text = spec.drive_label
	_values["Leistung"].text = "%d kW (%d PS)" % [roundi(spec.power_kw), roundi(spec.power_kw * 1.36)]
	_values["Leergewicht"].text = _number(spec.total_mass() / 1000.0, 1) + " t"
	_values["Höchsttempo"].text = "%d km/h" % roundi(spec.top_speed_kmh)


func first_focus() -> Control:
	return _cards[GameSession.bus]
