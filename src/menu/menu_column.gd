class_name MenuColumn
extends PanelContainer
## Leiste des Hauptmenüs: Linienfahrt oder freie Fahrt, die Auswahlkarten und der Start.

signal page_requested(page: Page)
signal mode_chosen(mode: GameSession.Mode)
signal start_requested
signal settings_requested

enum Page { LINE, DEPARTURE, START, BUS, SKY }

const WIDTH: float = 500.0
const _CAPTIONS: Dictionary[Page, String] = {
	Page.LINE: "Linie",
	Page.DEPARTURE: "Abfahrt",
	Page.START: "Start",
	Page.BUS: "Bus",
	Page.SKY: "Wetter",
}

var cards: Dictionary[Page, ChoiceCard] = {}

var _modes: Segments = Segments.create(["Linienfahrt", "Freie Fahrt"])
var _start: Button = Button.new()
var _settings: IconButton = IconButton.create("Einstellungen", Glyph.Kind.SETTINGS)


func _init() -> void:
	UiStyle.frost(self, 0, 44.0)
	UiStyle.add_right_edge(self)
	custom_minimum_size.x = WIDTH
	set_anchors_preset(Control.PRESET_LEFT_WIDE)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	column.add_child(UiStyle.label("Bus-Simulator", 46, UiStyle.TEXT, UiStyle.Weight.LIGHT))
	column.add_child(UiStyle.label("Ochtendung – Bassenheim – Mülheim-Kärlich", 18, UiStyle.TEXT_MUTED))
	_add_gap(column, 16.0)
	_modes.chosen.connect(func(index: int) -> void: mode_chosen.emit(index as GameSession.Mode))
	column.add_child(_modes)
	_add_gap(column, 6.0)
	for page: Page in _CAPTIONS:
		var card: ChoiceCard = ChoiceCard.new(_CAPTIONS[page])
		card.pressed.connect(page_requested.emit.bind(page))
		column.add_child(card)
		cards[page] = card
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	_start.text = "Fahrt starten"
	_start.theme_type_variation = &"Primary"
	_start.add_theme_font_size_override("font_size", 22)
	_start.custom_minimum_size.y = 62.0
	_start.pressed.connect(start_requested.emit)
	column.add_child(_start)
	_add_gap(column, 4.0)
	_add_small_buttons(column)


func _add_small_buttons(column: VBoxContainer) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	column.add_child(line)
	_settings.pressed.connect(settings_requested.emit)
	var leave: IconButton = IconButton.create("Beenden", Glyph.Kind.EXIT)
	leave.pressed.connect(func() -> void: get_tree().quit())
	for button: IconButton in [_settings, leave] as Array[IconButton]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(button)


static func _add_gap(column: VBoxContainer, height: float) -> void:
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = height
	column.add_child(gap)


## Überträgt die Auswahl auf die Karten.
func refresh() -> void:
	var is_line: bool = GameSession.mode == GameSession.Mode.LINE
	_modes.select(GameSession.mode)
	cards[Page.LINE].visible = is_line
	cards[Page.DEPARTURE].visible = is_line
	cards[Page.START].visible = not is_line
	if is_line:
		var trip: Trip = GameSession.trip()
		var last: int = trip.route.stops.size() - 1
		cards[Page.LINE].line = trip.route.line
		cards[Page.LINE].show_choice(trip.route.destination, "ab %s" % trip.route.stops[0].full_name())
		cards[Page.DEPARTURE].glyph = Glyph.Kind.CLOCK
		cards[Page.DEPARTURE].show_choice(
			"%s Uhr" % trip.planned_text(0), "an %s, %s" % [trip.planned_text(last), trip.route.stops[last].full_name()]
		)
	else:
		var start: GameSession.StartPoint = GameSession.current_start()
		cards[Page.START].glyph = Glyph.Kind.PIN
		cards[Page.START].show_choice(
			start.stop.name, "%s   ·   Richtung %s" % [start.stop.village, start.route.destination]
		)
	var spec: BusSpec = BusSpec.create(GameSession.bus)
	cards[Page.BUS].glyph = Glyph.Kind.BUS
	cards[Page.BUS].show_choice(spec.display_name, BusPage.summary_of(spec))
	_refresh_sky(is_line)


func _refresh_sky(is_line: bool) -> void:
	var weather: SettingDefinition = Settings.definition_of(SettingKeys.WEATHER)
	var chosen: int = Settings.get_int(SettingKeys.WEATHER)
	cards[Page.SKY].glyph = Glyph.Kind.CHANGING + chosen
	var parts: PackedStringArray = [
		Season.NAMES[Settings.get_int(SettingKeys.SEASON)], "%d °C" % roundi(Atmosphere.temperature()),
	]
	if not is_line:
		parts.append("%s Uhr" % Atmosphere.clock_text())
	cards[Page.SKY].show_choice(weather.choices[chosen], "   ·   ".join(parts))


## Hebt die Karte der offenen Seite hervor; -1 für keine.
func mark(page: int) -> void:
	for candidate: Page in cards:
		cards[candidate].set_pressed_no_signal(candidate == page)
		cards[candidate].queue_redraw()


func focus_start() -> void:
	_start.grab_focus()


func focus_settings() -> void:
	_settings.grab_focus()
