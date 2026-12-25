class_name BuildingFittings
extends RefCounted
## Setzt vorgefertigte Teile aus [BuildingKit] an Fenster, Türen und Dächer eines Gebäudes.

const _CLAY: Color = Color(0.46, 0.3, 0.23)
## Alle Schüsseln zielen auf denselben Satelliten im Südsüdosten.
const _SATELLITE: Vector3 = Vector3(0.259, 0.0, 0.966)

var _canvas: PartCanvas
var _model: BuildingModel
var _style: BuildingStyle
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _shutter: BuildingKit.Part
var _flowers: BuildingKit.Part


func _init(canvas: PartCanvas, model: BuildingModel) -> void:
	_canvas = canvas
	_model = model
	_style = model.style
	_random.seed = model.building.variation + 77
	_shutter = (
		BuildingKit.Part.SHUTTER_LOUVRE if _random.randf() < 0.65 else BuildingKit.Part.SHUTTER_BOARD
	)
	_flowers = [
		BuildingKit.Part.FLOWERS_RED, BuildingKit.Part.FLOWERS_MIXED, BuildingKit.Part.FLOWERS_WHITE
	][mini(int(_random.randf() * 4.0), 2) if _random.randf() < 0.6 else 0]


## Lage auf einer Wandöffnung, gemessen ab ihrer linken unteren Ecke.
static func _on_panel(
	panel: BuildingModel.WallPanel, x: float, y: float, out: float, scale: Vector3 = Vector3.ONE
) -> Transform3D:
	return Transform3D(
		Basis(panel.right * scale.x, panel.up * scale.y, panel.right.cross(panel.up) * scale.z),
		panel.at(x, y, out)
	)


func add_window(panel: BuildingModel.WallPanel) -> void:
	var is_tall: bool = panel.size.y > 2.0
	if panel.size.y < 0.6:
		return
	if panel.balcony:
		_add_balcony_rail(panel)
	elif is_tall:
		_add_french_balcony(panel)
		return
	if is_tall:
		return
	var leaf: float = panel.size.x * 0.5
	var is_shuttered: bool = (
		_style.has_shutters and panel.clearance > leaf + 0.06 and panel.size.x < 1.7
		and panel.size.y > 1.0
	)
	if is_shuttered:
		var scale: Vector3 = Vector3(leaf, panel.size.y, 1.0)
		# Vor Fachwerk liegen die Läden auf den Balken auf.
		var out: float = 0.024 if _style.has_timber_frame else 0.0
		_canvas.place(_shutter, _on_panel(panel, -leaf - 0.02, 0.0, out, scale), _style.shutter_color)
		_canvas.place(
			_shutter, _on_panel(panel, panel.size.x + 0.02, 0.0, out, scale), _style.shutter_color
		)
	var is_dormer: bool = panel.clearance < 0.05
	if (
		_style.has_flower_boxes and panel.wall.is_front and panel.size.x > 0.85 and not is_dormer
		and _random.randf() < 0.8
	):
		_canvas.place(_flowers, _on_panel(
			panel, 0.0, 0.0, 0.0, Vector3(panel.size.x, 1.0, 1.0)
		))


func _rail_part() -> BuildingKit.Part:
	match _style.railing:
		BuildingStyle.Railing.BOARDS:
			return BuildingKit.Part.RAIL_BOARDS
		BuildingStyle.Railing.GLASS:
			return BuildingKit.Part.RAIL_GLASS
	return BuildingKit.Part.RAIL_BARS


func _rail_color() -> Color:
	if _style.railing == BuildingStyle.Railing.BOARDS:
		return Color(0.5, 0.34, 0.21) if _model.building.variation % 3 > 0 else Color(0.85, 0.84, 0.8)
	return [Color(0.62, 0.63, 0.64), Color(0.2, 0.2, 0.21), Color(0.86, 0.86, 0.85)][
		absi(_model.building.variation) % 3
	]


## Geländer entlang einer Strecke aus Feldern von etwa einem Meter.
func _add_rail(from: Vector3, to: Vector3) -> void:
	var length: float = from.distance_to(to)
	var count: int = maxi(1, roundi(length))
	var along: Vector3 = (to - from) / count
	var out: Vector3 = along.cross(Vector3.UP).normalized()
	for number: int in count:
		_canvas.place(
			_rail_part(), Transform3D(Basis(along, Vector3.UP, out), from + along * number), _rail_color()
		)


func _add_balcony_rail(panel: BuildingModel.WallPanel) -> void:
	if _style.railing == BuildingStyle.Railing.SOLID:
		return
	const DEPTH: float = 1.44
	var reach: float = 0.5
	var left: float = -reach
	var right: float = panel.size.x + reach
	_add_rail(panel.at(left, -0.03, 0.0), panel.at(left, -0.03, DEPTH))
	_add_rail(panel.at(left, -0.03, DEPTH), panel.at(right, -0.03, DEPTH))
	_add_rail(panel.at(right, -0.03, DEPTH), panel.at(right, -0.03, 0.0))


## Bodentiefe Fenster ohne Austritt bekommen ein Geländer direkt an der Wand.
func _add_french_balcony(panel: BuildingModel.WallPanel) -> void:
	var foot: Vector3 = panel.at(panel.size.x * 0.5, 0.0, 0.5)
	if foot.y - _model.ground_at(Vector2(foot.x, foot.z)) > 0.9:
		_add_rail(panel.at(-0.06, -0.02, 0.07), panel.at(panel.size.x + 0.06, -0.02, 0.07))
	elif _random.randf() < 0.16 and panel.size.x > 1.8:
		_canvas.place(BuildingKit.Part.AWNING, _on_panel(
			panel, -0.4, panel.size.y + 0.2, 0.0, Vector3(panel.size.x + 0.8, 1.0, 1.0)
		))


func add_door(panel: BuildingModel.WallPanel) -> void:
	if _style.kind not in WorldTypes.DWELLINGS:
		return
	var beside: float = panel.size.x + 0.32
	if panel.clearance > 0.55:
		if _random.randf() < 0.75:
			_canvas.place(BuildingKit.Part.WALL_LAMP, _on_panel(panel, beside, 1.85, 0.0))
		if _random.randf() < 0.6:
			var color: Color = [
				Color(0.86, 0.86, 0.85), Color(0.22, 0.22, 0.23), Color(0.6, 0.61, 0.62), Color(0.32, 0.18, 0.12)
			][_random.randi_range(0, 3)]
			_canvas.place(BuildingKit.Part.MAILBOX, _on_panel(panel, beside + 0.06, 1.25, 0.0), color)
	const SEAT_ROOM: float = 1.0
	var room: float = _model.room_before(panel.origin, panel.right.cross(panel.up), SEAT_ROOM)
	if _random.randf() < 0.3:
		var scale: Vector3 = Vector3.ONE * _random.randf_range(0.85, 1.1)
		if room >= 0.75:
			_canvas.place(BuildingKit.Part.PLANTER, _on_panel(panel, -0.02, -0.02, 0.32, scale))
	if panel.clearance > 1.3 and _random.randf() < 0.12 and room >= SEAT_ROOM:
		var place: Vector3 = panel.at(-1.2, 0.0, 0.3)
		var ground: float = _model.ground_at(Vector2(place.x, place.z))
		_canvas.place(BuildingKit.Part.BENCH, _on_panel(panel, -1.2, ground - panel.origin.y, 0.02))


func add_roof() -> void:
	if _model.tower != null or _model.plan.wings.is_empty() or not _style.is_tiled():
		return
	for wing: RoofWing in _model.plan.wings:
		_add_ridge_caps(wing)
	for chimney: Vector3 in _model.chimneys:
		_top_chimney(chimney)
	if _style.kind not in WorldTypes.DWELLINGS or _style.shape != WorldTypes.RoofShape.GABLED:
		return
	var main: RoofWing = _model.plan.wings[0]
	var ridge: float = _model.floor_height + _style.eaves + main.rise + BuildingModel.ROOF_LIFT
	if _style.era in [BuildingStyle.Era.OLD, BuildingStyle.Era.POSTWAR] and _random.randf() < 0.16:
		var foot: Vector2 = main.point(main.half_length * 0.6, 0.0)
		_canvas.place(BuildingKit.Part.ANTENNA, Transform3D(
			Basis(Vector3.UP, 0.6), Vector3(foot.x, ridge, foot.y)
		))
	if _style.era == BuildingStyle.Era.MODERN and not _style.has_chimney:
		var flue: Vector2 = main.point(-main.half_length * 0.55, 0.6)
		_canvas.place(BuildingKit.Part.FLUE, Transform3D(Basis.IDENTITY, Vector3(flue.x, ridge - 0.5, flue.y)))
	_add_vents(main)
	if main.rise > 2.4 and not main.hipped and _model.plan.wings.size() == 1 and _random.randf() < 0.4:
		_add_snow_guards(main)


## Punkt auf der Dachfläche des Hauptflügels, [param side] quer zum First in Metern.
func _on_roof(wing: RoofWing, along: float, side: float) -> Vector3:
	var place: Vector2 = wing.point(along, side)
	return Vector3(
		place.x, _model.floor_height + _style.eaves + wing.height_at(place) + BuildingModel.ROOF_LIFT,
		place.y
	)


func _add_ridge_caps(wing: RoofWing) -> void:
	if _style.roof_layer == BuildingStyle.Layer.SLATE:
		return
	var span: Vector2 = BuildingRoofMesher.ridge_span(wing, _style)
	var length: float = span.y - span.x
	if length < 0.5:
		return
	var axis: Vector3 = Vector3(wing.axis.x, 0.0, wing.axis.y)
	var count: int = roundi(length / BuildingKit.RIDGE_CAP_LENGTH)
	var stretch: float = length / (count * BuildingKit.RIDGE_CAP_LENGTH)
	var basis: Basis = Basis(axis * stretch, Vector3.UP, axis.cross(Vector3.UP))
	for number: int in count:
		var tone: float = _random.randf_range(0.82, 1.0)
		var place: Vector2 = wing.point(span.x + length * number / count, 0.0)
		var top: float = _model.floor_height + _style.eaves + wing.rise + BuildingModel.ROOF_LIFT + 0.03
		_canvas.place(
			BuildingKit.Part.RIDGE_CAP, Transform3D(basis, Vector3(place.x, top, place.y)),
			_style.roof_color * tone
		)


func _top_chimney(chimney: Vector3) -> void:
	var axis: Vector2 = _model.plan.wings[0].axis
	var turn: Basis = Basis(Vector3(axis.x, 0.0, axis.y), Vector3.UP, Vector3(-axis.y, 0.0, axis.x))
	var top: Vector3 = Vector3(
		chimney.x, _model.floor_height + _style.eaves + chimney.y + 0.08, chimney.z
	)
	var choice: float = _random.randf()
	if choice < 0.5:
		_canvas.place(BuildingKit.Part.CHIMNEY_POT, Transform3D(turn, top), _CLAY / _CLAY.r)
	elif choice < 0.78:
		_canvas.place(BuildingKit.Part.CHIMNEY_HOOD, Transform3D(turn, top))
	if _style.has_dish:
		var facing: Basis = Basis(Vector3.UP.cross(_SATELLITE), Vector3.UP, _SATELLITE)
		var color: Color = Color(0.8, 0.8, 0.79) if _random.randf() < 0.7 else Color(0.3, 0.3, 0.31)
		_canvas.place(BuildingKit.Part.DISH, Transform3D(
			facing, top + _SATELLITE * 0.42 + Vector3.DOWN * 0.25
		), color)


func _add_vents(main: RoofWing) -> void:
	for number: int in _random.randi_range(1, 2):
		var side: float = main.half_width * (0.45 if number == 0 else -0.5)
		_canvas.place(BuildingKit.Part.VENT_PIPE, Transform3D(
			Basis.IDENTITY, _on_roof(main, main.half_length * (0.35 - 0.8 * number), side)
		), _style.roof_color * 0.85 if _style.roof_layer != BuildingStyle.Layer.SLATE else Color(0.3, 0.3, 0.32))


func _add_snow_guards(main: RoofWing) -> void:
	var axis: Vector3 = Vector3(main.axis.x, 0.0, main.axis.y)
	var slope: float = main.rise / main.half_width
	var count: int = floori(main.half_length * 2.0)
	for side: float in [-1.0, 1.0] as Array[float]:
		var across: Vector3 = Vector3(main.across().x, 0.0, main.across().y) * side
		var normal: Vector3 = (across * slope + Vector3.UP).normalized()
		var basis: Basis = Basis(axis, normal, axis.cross(normal))
		for number: int in count:
			_canvas.place(BuildingKit.Part.SNOW_GUARD, Transform3D(
				basis, _on_roof(main, -count * 0.5 + number, side * (main.half_width - 0.35))
			), Color(0.36, 0.36, 0.38))
