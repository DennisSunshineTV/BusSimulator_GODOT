class_name ShowroomDesign
extends RefCounted
## Ausstellungsräume: Möbelhaus, Küchen, Betten, Fahrräder, Autos, Kaminöfen, Bad, Böden und Museum.

const Look := InteriorCanvas.Look

var _canvas: InteriorCanvas
var _layout: RoomLayout
var _plan: InteriorPlan
var _style: RoomStyle
## Freie Fläche hinter dem Eingang.
var _floor: Rect2


static func furnish(canvas: InteriorCanvas, layout: RoomLayout, plan: InteriorPlan, style: RoomStyle) -> void:
	var design: ShowroomDesign = ShowroomDesign.new()
	design._canvas = canvas
	design._layout = layout
	design._plan = plan
	design._style = style
	var area: Rect2 = layout.extent
	design._floor = Rect2(area.position.x + 0.9, 2.6, area.size.x - 1.8, area.end.y - 4.0)
	ServiceDesign.add_reception(canvas, layout, plan, style)
	match plan.building.trade:
		"Autohaus", "Autovermietung":
			design._show_cars()
		"Fahrräder":
			design._show_bicycles()
		"Motorräder":
			design._show_motorcycles()
		"Küchen":
			design._show_kitchens()
		"Betten":
			design._show_beds()
		"Kaminöfen":
			design._show_stoves()
		"Badstudio", "Fliesen":
			design._show_bathrooms()
		"Bodenbeläge":
			design._show_samples(Look.PLANKS)
		"Sonnenschutz":
			design._show_samples(Look.CLOTH)
		"Museum":
			design._show_exhibits()
		_:
			design._show_furniture()
	Furnisher.add_plants(canvas, layout, 4)
	Furnisher.add_pictures(canvas, layout, 6)


## Stellt sich vor jedes [param every]-te Ausstellungsstück ein Kunde.
func _visit(places: Array[Transform3D], depth: float, every: int) -> void:
	for index: int in places.size():
		if index % every == 1:
			_canvas.spot(places[index], Vector3(0.2, 0.0, depth), true)


func _show_cars() -> void:
	var places: Array[Transform3D] = _layout.grid(
		Vector2(1.9, 4.5), Vector2(3.9, 6.0), Vector2(0.45, -1.0), _floor, 0.75, 14
	)
	for place: Transform3D in places:
		var look: int = _canvas.random.randi() & 0xFFFF
		WorkGear.car(_canvas, place, look, CarLibrary.paint_of(look))
		_canvas.obstruct(place, Vector3(0.0, 0.7, 0.0), Vector3(1.8, 1.4, 4.3))
		# Preisschild auf einem Ständer neben der Tür.
		var stand: Transform3D = place.translated_local(Vector3(1.25, 0.0, 1.5))
		_canvas.tube(stand, Vector3.ZERO, Vector3(0.0, 1.0, 0.0), 0.012, Color(0.5, 0.5, 0.52))
		_canvas.box(stand, Vector3(0.0, 1.12, 0.0), Vector3(0.3, 0.22, 0.012), Color(0.92, 0.92, 0.9), Look.PAINT, 0.5, 0)
		var price: String = "%d.%d90 €" % [_canvas.random.randi_range(9, 48), _canvas.random.randi_range(1, 9)]
		_canvas.label(stand, Vector3(0.0, 1.12, 0.009), price, 0.055, 0.28, Color(0.1, 0.1, 0.1))
	_visit(places, 2.9, 3)
	_place_desks(2)
	for place: Transform3D in _layout.along_walls(Vector2(0.75, 0.75), 0.0, 3):
		WorkGear.tyres(_canvas, place, 4)


func _show_bicycles() -> void:
	const RACK: Vector2 = Vector2(1.2, 0.45)
	var tall: float = minf(2.1, _plan.height - 0.3)
	for place: Transform3D in _layout.along_walls(RACK, 2.0, 14):
		Shelving.rack(_canvas, place, Vector3(RACK.x, tall, RACK.y), 5, Assortment.Topic.SPORT)
	var places: Array[Transform3D] = _layout.grid(
		Vector2(0.56, 1.75), Vector2(0.86, 3.3), Vector2(0.0, -1.0), _floor.grow_individual(-0.8, 0.0, -0.8, 0.0), 0.0, 150
	)
	for place: Transform3D in places:
		SportGear.bicycle(_canvas, place, _canvas.pick(Assortment.bright()) * _canvas.random.randf_range(0.5, 1.0))
	_visit(places, 1.6, 9)


func _show_motorcycles() -> void:
	var places: Array[Transform3D] = _layout.grid(
		Vector2(0.9, 2.1), Vector2(1.75, 3.5), Vector2(0.3, -1.0), _floor, 0.4, 36
	)
	for place: Transform3D in places:
		SportGear.motorcycle(_canvas, place, _canvas.pick(Assortment.bright()) * _canvas.random.randf_range(0.4, 1.0))
	_visit(places, 1.7, 4)
	for place: Transform3D in _layout.along_walls(Vector2(1.5, 0.55), 2.0, 8):
		Fittings.clothes_wall(_canvas, place, Vector3(1.5, minf(2.3, _plan.height - 0.3), 0.55))


func _show_kitchens() -> void:
	const FRONTS: PackedColorArray = [
		Color(0.88, 0.88, 0.86), Color(0.3, 0.33, 0.35), Color(0.56, 0.62, 0.58), Color(0.62, 0.47, 0.31),
		Color(0.2, 0.27, 0.36), Color(0.8, 0.76, 0.68),
	]
	const LINE: Vector2 = Vector2(3.6, 0.7)
	for place: Transform3D in _layout.along_walls(LINE, 2.0, 9):
		HomeWares.kitchen_line(_canvas, place, LINE.x - 0.25, _canvas.pick(FRONTS))
	var places: Array[Transform3D] = _layout.grid(
		Vector2(2.3, 1.9), Vector2(4.4, 3.9), Vector2(0.0, -1.0), _floor.grow(-0.7), 0.7, 14
	)
	for place: Transform3D in places:
		HomeWares.kitchen_island(_canvas, place, 2.1, _canvas.pick(FRONTS))
		Seating.pendant(_canvas, place, _plan.height, 1.85, _style.accent)
	_visit(places, 1.6, 3)
	_place_desks(2)


func _show_beds() -> void:
	const WIDTHS: PackedFloat32Array = [1.8, 1.4, 1.6, 0.9]
	for place: Transform3D in _layout.along_walls(Vector2(2.3, 0.64), 2.0, 8):
		HomeWares.wardrobe(_canvas, place, 2.25, minf(2.15, _plan.height - 0.25))
	var places: Array[Transform3D] = _layout.grid(
		Vector2(1.9, 2.2), Vector2(3.0, 3.6), Vector2(0.0, -1.0), _floor.grow(-0.6), 0.7, 40
	)
	for index: int in places.size():
		HomeWares.bed(_canvas, places[index], WIDTHS[index % WIDTHS.size()])
	_visit(places, 1.6, 4)


func _show_stoves() -> void:
	for place: Transform3D in _layout.along_walls(Vector2(1.7, 1.0), 2.0, 12):
		HomeWares.stove(_canvas, place, _plan.height)
	var places: Array[Transform3D] = _layout.grid(
		Vector2(1.0, 1.0), Vector2(3.0, 3.0), Vector2(0.0, -1.0), _floor.grow(-1.2), 0.8, 24
	)
	for place: Transform3D in places:
		HomeWares.stove(_canvas, place, _plan.height)
	_visit(places, 1.3, 3)


func _show_bathrooms() -> void:
	var walls: Array[Transform3D] = _layout.along_walls(Vector2(2.05, 1.05), 2.0, 9)
	for index: int in walls.size():
		HomeWares.bathroom(_canvas, walls[index], index % 3 == 2)
	_visit(walls, 1.3, 4)
	_show_samples(Look.TILES)


func _show_samples(look: InteriorCanvas.Look) -> void:
	const WALL: Vector2 = Vector2(1.6, 0.36)
	var tall: float = minf(2.3, _plan.height - 0.3)
	for place: Transform3D in _layout.along_walls(WALL, 2.0, 24):
		HomeWares.sample_wall(_canvas, place, tall, look)
	var places: Array[Transform3D] = _layout.grid(
		Vector2(1.6, 0.8), Vector2(3.1, 2.7), Vector2(0.0, -1.0), _floor.grow(-0.9), 0.85, 30
	)
	for place: Transform3D in places:
		for turn: float in [0.0, PI] as Array[float]:
			HomeWares.sample_wall(
				_canvas, place * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO).translated_local(Vector3(0.0, 0.0, 0.17)),
				1.65, look
			)
	_visit(places, 1.2, 4)


## Wohnzimmer, Schlafzimmer und Essplätze im Wechsel, Schränke an den Wänden.
func _show_furniture() -> void:
	for place: Transform3D in _layout.along_walls(Vector2(2.3, 0.64), 2.0, 14):
		HomeWares.wardrobe(_canvas, place, 2.25, minf(2.15, _plan.height - 0.25))
	var places: Array[Transform3D] = _layout.grid(
		Vector2(2.7, 2.9), Vector2(4.1, 4.4), Vector2(0.0, -1.0), _floor.grow(-0.5), 0.6, 36
	)
	for index: int in places.size():
		match index % 5:
			0, 2:
				HomeWares.living_set(_canvas, places[index])
			1:
				HomeWares.bed(_canvas, places[index], 1.8)
				HomeWares.floor_lamp(_canvas, places[index].translated_local(Vector3(1.2, 0.0, -0.9)))
			3:
				Seating.dining_set(_canvas, places[index], 4, HomeWares.any_wood(_canvas), _style.accent, 0)
				Seating.pendant(_canvas, places[index], _plan.height, 1.75, _style.accent)
			_:
				Seating.sofa(_canvas, places[index], 2.4, _canvas.pick(Assortment.fabric()))
	_visit(places, 1.9, 4)


## Vitrinen auf Sockeln.
func _show_exhibits() -> void:
	var places: Array[Transform3D] = _layout.grid(
		Vector2(0.8, 0.8), Vector2(2.7, 2.6), Vector2(0.0, -1.0), _floor.grow(-0.6), 0.8, 40
	)
	for place: Transform3D in places:
		_canvas.box(place, Vector3(0.0, 0.45, 0.0), Vector3(0.7, 0.9, 0.7), Color(0.88, 0.87, 0.84))
		_canvas.pane(place, Vector3(0.0, 1.22, 0.0), Vector3(0.62, 0.62, 0.62))
		_canvas.turned(
			place, Vector3(0.0, 0.9, 0.0),
			[
				Vector2(0.0, 0.4), Vector2(0.07, 0.4), Vector2(0.05, 0.32), Vector2(_canvas.random.randf_range(0.1, 0.18), 0.18),
				Vector2(0.06, 0.0)
			], HomeWares.any_wood(_canvas) * Color(1.0, 0.8, 0.65), Look.PAINT, 0.4
		)
		_canvas.obstruct(place, Vector3(0.0, 0.8, 0.0), Vector3(0.7, 1.6, 0.7))
	_visit(places, 1.0, 3)


## Tische für die Beratung.
func _place_desks(most: int) -> void:
	for place: Transform3D in _layout.along_walls(Vector2(1.7, 2.6), 0.0, most):
		Fittings.desk(_canvas, place, _style.wood, _style.accent, true)
		_canvas.spot(place, Vector3(-0.2, 0.0, -0.55), false, true, true)
