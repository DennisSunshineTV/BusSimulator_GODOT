class_name OnboardScreen
extends RefCounted
## Bild des Bordrechners: Uhr, Linie und Ziel, Grundriss mit Türen.

const _HEADER: float = 44.0

static var _badge: StyleBoxFlat
static var _hull: StyleBoxFlat


static func draw(panel: InstrumentPanel, bus: Bus, area: Rect2) -> void:
	if _badge == null:
		_badge = _box(InstrumentPanel.AMBER, 7)
		_hull = _box(Color(0.17, 0.24, 0.33), 6)
	panel.draw_rect(area, Color(0.02, 0.036, 0.06))
	panel.draw_rect(Rect2(area.position, Vector2(area.size.x, _HEADER)), Color(0.06, 0.15, 0.27))
	panel.write(area.position + Vector2(62.0, 22.0), Atmosphere.clock_text(), 25, InstrumentPanel.WHITE)
	panel.write(
		Vector2(area.end.x - 52.0, 22.0), "%d °C" % roundi(Atmosphere.temperature()), 21, InstrumentPanel.WHITE
	)
	var middle: float = area.get_center().x
	var equipment: BusEquipment = bus.equipment
	if equipment.line != "":
		panel.draw_style_box(_badge, Rect2(area.position + Vector2(18.0, 58.0), Vector2(76.0, 40.0)))
		panel.write(area.position + Vector2(56.0, 78.0), equipment.line, 27, Color(0.05, 0.04, 0.02), 68.0)
		panel.write(Vector2(area.position.x + 210.0, 78.0), equipment.destination, 21, InstrumentPanel.WHITE, 212.0)
	_draw_plan(panel, bus, Rect2(area.position.x + 24.0, 150.0, area.size.x - 48.0, 50.0))
	panel.write(Vector2(middle, 240.0), bus.spec.display_name, 20, InstrumentPanel.WHITE)
	panel.write(Vector2(middle, 268.0), bus.spec.drive_label, 15, InstrumentPanel.MUTED, area.size.x - 40.0)


static func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	return box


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
			Rect2(x, body.position.y - 6.0 - opening * 12.0, width, 9.0),
			InstrumentPanel.RED if opening > 0.0 else InstrumentPanel.GREEN
		)
		panel.write(Vector2(x + width * 0.5, body.position.y + 24.0), str(index + 1), 18, InstrumentPanel.WHITE)
