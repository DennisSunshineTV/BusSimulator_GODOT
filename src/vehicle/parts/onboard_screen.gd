class_name OnboardScreen
extends RefCounted
## Bild des Bordrechners: Uhr, Linie und Ziel, die nächsten Halte und der Grundriss mit Türen.

const _HEADER: float = 40.0
const _STOPS_FROM: float = 116.0
const _STOP_PITCH: float = 32.0
const _MARGIN: float = 16.0

static var _badge: StyleBoxFlat
static var _hull: StyleBoxFlat


static func draw(panel: InstrumentPanel, bus: Bus, area: Rect2) -> void:
	if _badge == null:
		_badge = UiStyle.flat(InstrumentPanel.AMBER, 7)
		_hull = UiStyle.flat(Color(0.17, 0.24, 0.33), 6)
	var equipment: BusEquipment = bus.equipment
	panel.draw_rect(area, Color(0.02, 0.036, 0.06))
	_draw_header(panel, equipment, area)
	if equipment.line != "":
		panel.draw_style_box(_badge, Rect2(area.position + Vector2(_MARGIN, 50.0), Vector2(76.0, 38.0)))
		panel.write(area.position + Vector2(_MARGIN + 38.0, 69.0), equipment.line, 27, Color(0.05, 0.04, 0.02), 68.0)
	var left: float = area.position.x + _MARGIN + (88.0 if equipment.line != "" else 0.0)
	panel.write_from(
		Vector2(left, 69.0), equipment.destination, 22, InstrumentPanel.WHITE, area.end.x - _MARGIN - left
	)
	if equipment.route_info != null:
		_draw_stops(panel, equipment, area)
	else:
		var middle: float = area.get_center().x
		panel.write(Vector2(middle, 146.0), bus.spec.display_name, 24, InstrumentPanel.WHITE)
		panel.write(Vector2(middle, 178.0), bus.spec.drive_label, 16, InstrumentPanel.MUTED, area.size.x - 40.0)
	_draw_plan(panel, bus, Rect2(area.position.x + _MARGIN, 240.0, area.size.x - _MARGIN * 2.0, 44.0))


static func _draw_header(panel: InstrumentPanel, equipment: BusEquipment, area: Rect2) -> void:
	var middle: float = _HEADER * 0.5
	panel.draw_rect(Rect2(area.position, Vector2(area.size.x, _HEADER)), Color(0.06, 0.15, 0.27))
	panel.write_from(Vector2(area.position.x + _MARGIN, middle), Atmosphere.clock_text(), 25, InstrumentPanel.WHITE)
	var info: RouteInfo = equipment.route_info
	if info != null:
		panel.write(Vector2(area.get_center().x + 14.0, middle), info.delay_text, 21, UiStyle.delay_color(info.delay))
	panel.write(
		Vector2(area.end.x - 42.0, middle), "%d °C" % roundi(Atmosphere.temperature()), 19, InstrumentPanel.WHITE
	)


## Die nächsten Halte mit Abfahrtszeit; ein Haltewunsch färbt die oberste Zeile.
static func _draw_stops(panel: InstrumentPanel, equipment: BusEquipment, area: Rect2) -> void:
	const TIME_WIDTH: float = 66.0
	var info: RouteInfo = equipment.route_info
	var left: float = area.position.x + _MARGIN
	for index: int in mini(info.stops.size(), RouteInfo.SHOWN):
		var y: float = _STOPS_FROM + index * _STOP_PITCH
		var color: Color = InstrumentPanel.MUTED
		if index == 0:
			color = InstrumentPanel.WHITE
			panel.draw_rect(
				Rect2(area.position.x, y - _STOP_PITCH * 0.5, area.size.x, _STOP_PITCH),
				Color(0.72, 0.07, 0.05) if equipment.is_stop_wanted else Color(0.09, 0.13, 0.19)
			)
		panel.write_from(Vector2(left, y), info.times[index], 20, color)
		panel.write_from(
			Vector2(left + TIME_WIDTH, y), info.stops[index], 20, color, area.size.x - _MARGIN * 2.0 - TIME_WIDTH
		)


## Grundriss von oben, vorn ist links; die Türen liegen dann oben.
static func _draw_plan(panel: InstrumentPanel, bus: Bus, body: Rect2) -> void:
	var length: float = bus.spec.length
	for segment: BusSpec.Segment in bus.spec.segments:
		var from: float = body.position.x + segment.front / length * body.size.x
		var to: float = body.position.x + segment.back / length * body.size.x
		panel.draw_style_box(_hull, Rect2(from, body.position.y, to - from, body.size.y))
	for index: int in bus.spec.doors.size():
		var door: BusSpec.Door = bus.spec.doors[index]
		var x: float = body.position.x + (door.station - door.width * 0.5) / length * body.size.x
		var width: float = maxf(14.0, door.width / length * body.size.x)
		var opening: float = bus.equipment.door_opening[index]
		panel.draw_rect(
			Rect2(x, body.position.y - 5.0 - opening * 8.0, width, 8.0),
			InstrumentPanel.RED if opening > 0.0 else InstrumentPanel.GREEN
		)
		panel.write(Vector2(x + width * 0.5, body.position.y + 24.0), str(index + 1), 18, InstrumentPanel.WHITE)
