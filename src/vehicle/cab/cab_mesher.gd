class_name CabMesher
extends RefCounted
## Setzt den Fahrerplatz zusammen: Podest, Pedale, Kassentür, Trennwand, Überkopfkonsole.

const _PARTITION: float = 2.06

var _kit: CabKit


static func build(plan: BodyPlan) -> PartSet:
	var parts: PartSet = PartSet.new()
	var mesher: CabMesher = CabMesher.new()
	mesher._kit = CabKit.new(plan, parts)
	mesher._add_platform()
	mesher._add_pedals()
	DashboardMesher.build(mesher._kit)
	SwitchMesher.build(mesher._kit)
	DriverSeatMesher.build(mesher._kit)
	mesher._add_cash_desk()
	mesher._add_partition()
	mesher._add_overhead()
	mesher._add_pillars()
	mesher._keep_behind_windscreen()
	return parts


## Schiebt alles, was vor die geneigte Frontscheibe ragen würde, dahinter.
func _keep_behind_windscreen() -> void:
	var front: BodyPanel = _kit.plan.front
	var reach: float = _kit.plan.z(1.1)
	for id: StringName in [PartSet.PLASTIC, PartSet.FLOOR] as Array[StringName]:
		var surface: SurfaceBuilder = _kit.on(id)
		for index: int in surface.vertices.size():
			var vertex: Vector3 = surface.vertices[index]
			if vertex.z < reach:
				var skin: Vector3 = front.point(front.at_x(vertex.x), vertex.y, -BodyShape.LINING - 0.015)
				surface.vertices[index].z = maxf(vertex.z, skin.z)


func _add_platform() -> void:
	var low: float = BodyShape.BOTTOM + 0.02 - _kit.floor_y
	_kit.box(
		PartSet.FLOOR, _kit.at(-0.64, low * 0.5, 1.14), Vector3(1.14, -low, 1.96), 0.015,
		Color(0.16, 0.165, 0.175)
	)
	_kit.on(PartSet.RAIL).add_box(
		_kit.at(-0.09, 0.002, 1.45), Basis.from_scale(Vector3(0.018, 0.003, 0.5)), CabKit.YELLOW
	)


## Fahr- und Bremspedal mit Riffelung, links die Fußstütze.
func _add_pedals() -> void:
	for pedal: int in 2:
		var size: Vector3 = [Vector3(0.105, 0.022, 0.17), Vector3(0.085, 0.022, 0.26)][pedal]
		var tilt: Basis = Basis(Vector3.RIGHT, 0.75)
		var x: float = -0.56 + pedal * 0.16
		var center: Vector3 = _kit.at(x, 0.12, 0.66)
		_kit.box(PartSet.RUBBER, center, size, 0.008, CabKit.BLACK, tilt)
		for rib: int in 6:
			var along: float = (rib - 2.5) * size.z / 7.0
			_kit.box(
				PartSet.RUBBER, center + tilt * Vector3(0.0, 0.012, along), Vector3(size.x - 0.015, 0.006, 0.008), 0.002,
				CabKit.DASH_LOW, tilt
			)
		_kit.on(PartSet.STEEL).add_tube(
			center + tilt * Vector3(0.0, -0.01, -size.z * 0.4), _kit.at(x, 0.03, 0.52), 0.011,
			0.011, 8, CabKit.STEEL
		)
	_kit.box(
		PartSet.RUBBER, _kit.at(-0.86, 0.07, 0.66), Vector3(0.13, 0.025, 0.28), 0.008, CabKit.BLACK,
		Basis(Vector3.RIGHT, 0.6)
	)


## Kassentür mit Zahltisch, Fahrscheindrucker und Kartenleser zum Einstieg hin.
func _add_cash_desk() -> void:
	_kit.box(PartSet.PLASTIC, _kit.at(-0.052, 0.31, 1.62), Vector3(0.035, 0.7, 0.8), 0.014, CabKit.WALL)
	_kit.box(PartSet.PLASTIC, _kit.at(-0.052, 0.675, 1.62), Vector3(0.05, 0.03, 0.82), 0.012, CabKit.PANEL)
	# Zahltisch mit Münzmulde.
	_kit.box(PartSet.PLASTIC, _kit.at(-0.085, 0.715, 1.38), Vector3(0.23, 0.05, 0.3), 0.016, CabKit.DASH_LOW)
	SurfaceKit.pebble(
		_kit.on(PartSet.CHROME), Transform3D(Basis.IDENTITY, _kit.at(-0.05, 0.736, 1.47)), Vector3(0.11, 0.018, 0.085),
		3.0, CabKit.STEEL, 24, 6
	)
	# Drucker mit Bildschirm zum Fahrgast und herausstehendem Fahrschein.
	var body: Vector3 = _kit.at(-0.095, 0.815, 1.33)
	_kit.box(PartSet.PLASTIC, body, Vector3(0.17, 0.16, 0.17), 0.022, CabKit.PANEL)
	var slope: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -0.5), body + Vector3(0.082, 0.025, 0.0))
	_kit.box(PartSet.PLASTIC, slope.origin, Vector3(0.145, 0.1, 0.02), 0.008, CabKit.BLACK, slope.basis)
	SymbolSheet.add(
		_kit.on(PartSet.SYMBOL), slope.translated_local(Vector3(0.0, 0.004, 0.0108)), 0.07, SymbolSheet.Symbol.TICKET
	)
	_kit.on(PartSet.PLASTIC).add_box(
		body + Vector3(0.02, 0.1, 0.03), Basis(Vector3.RIGHT, 0.35) * Basis.from_scale(Vector3(0.03, 0.028, 0.0006)),
		Color(0.85, 0.85, 0.8)
	)
	_kit.box(PartSet.PLASTIC, body + Vector3(0.02, 0.08, 0.03), Vector3(0.085, 0.008, 0.02), 0.003, CabKit.BLACK)


func _add_partition() -> void:
	var top: float = _kit.plan.shape.roof - _kit.floor_y - 0.1
	var low: float = BodyShape.BOTTOM - _kit.floor_y + 0.03
	_kit.box(
		PartSet.PLASTIC, _kit.at(-0.64, (0.98 + low) * 0.5, _PARTITION), Vector3(1.16, 0.98 - low, 0.035),
		0.012, CabKit.WALL
	)
	InteriorMesher.add_glass(
		_kit.parts, _kit.at(-1.19, 1.0, _PARTITION), _kit.at(-0.1, top - 0.28, _PARTITION)
	)
	_kit.box(
		PartSet.PLASTIC, _kit.at(-0.6, top - 0.16, _PARTITION), Vector3(1.06, 0.3, 0.035), 0.012, CabKit.DASH_LOW
	)
	_kit.on(PartSet.RAIL).add_tube(
		_kit.at(-0.06, low, _PARTITION), _kit.at(-0.06, top, _PARTITION), 0.018, 0.018, 12, CabKit.YELLOW
	)
	# Schilder zum Fahrgastraum, Feuerlöscher und Verbandkasten.
	var sign_place: Transform3D = Transform3D(Basis.IDENTITY, _kit.at(-0.58, top - 0.16, _PARTITION + 0.0195))
	SymbolSheet.add(_kit.on(PartSet.SYMBOL), sign_place, 0.1, SymbolSheet.Symbol.NO_TALKING)
	var places: Array[SymbolSheet.Symbol] = [
		SymbolSheet.Symbol.NO_SMOKING, SymbolSheet.Symbol.NO_FOOD, SymbolSheet.Symbol.CAMERA,
		SymbolSheet.Symbol.FIRST_AID, SymbolSheet.Symbol.EXTINGUISHER,
	]
	for index: int in places.size():
		SymbolSheet.add(
			_kit.on(PartSet.SYMBOL),
			Transform3D(Basis.IDENTITY, _kit.at(-0.92 + index * 0.13, 0.86, _PARTITION + 0.0195)), 0.1, places[index]
		)
	ShapeKit.lathe(
		_kit.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, _kit.at(-0.2, 0.12, _PARTITION + 0.09)),
		[
			Vector2(0.0, 0.4), Vector2(0.018, 0.4), Vector2(0.02, 0.36), Vector2(0.05, 0.33),
			Vector2(0.066, 0.29), Vector2(0.068, 0.01), Vector2(0.06, 0.0), Vector2(0.0, 0.0),
		], 20, Color(0.62, 0.02, 0.02)
	)
	_kit.box(
		PartSet.PLASTIC, _kit.at(-0.5, 0.3, _PARTITION + 0.075), Vector3(0.3, 0.22, 0.11), 0.02, Color(0.02, 0.3, 0.14)
	)


## Konsole über der Frontscheibe mit Sonnenrollo, Leselampe und Kamera, dazu der Innenspiegel.
func _add_overhead() -> void:
	var display: float = _kit.plan.front_display_area().position.y - _kit.floor_y
	var ceiling: float = _kit.plan.shape.roof - 0.09 - _kit.floor_y
	var shelf: PackedVector3Array = [
		Vector3(0.36, display - 0.075, 0.0), Vector3(0.52, display - 0.085, 0.0), Vector3(0.68, display - 0.045, 0.0),
		Vector3(0.78, lerpf(display, ceiling, 0.45), 0.0), Vector3(0.8, ceiling, 0.0),
	]
	# Von unten sichtbar: Die Zeilen laufen von der Scheibe nach hinten.
	SurfaceKit.grid(
		_kit.on(PartSet.PLASTIC), SurfaceKit.steps(24), SurfaceKit.steps(14),
		func(column: float, row: float) -> Vector3:
			var spot: Vector3 = SurfaceKit.path_at(shelf, row)
			return _kit.at(lerpf(-1.16, 1.16, column), spot.y, spot.x),
		CabKit.DASH_LOW
	)
	# Sonnenrollo, eine Handbreit herausgezogen.
	ShapeKit.pipe(
		_kit.on(PartSet.PLASTIC),
		[_kit.at(-1.06, display - 0.105, 0.42), _kit.at(-0.1, display - 0.105, 0.42)], 0.024, 12, CabKit.PANEL
	)
	_kit.box(
		PartSet.PLASTIC, _kit.at(-0.58, display - 0.175, 0.415), Vector3(0.93, 0.13, 0.004), 0.0015, CabKit.DASH
	)
	_kit.box(
		PartSet.PLASTIC, _kit.at(-0.58, display - 0.243, 0.415), Vector3(0.94, 0.014, 0.014), 0.005, CabKit.BLACK
	)
	for x: float in [-0.62, 0.62] as Array[float]:
		_kit.on(PartSet.CEILING_LIGHT).add_box(
			_kit.at(x, display - 0.082, 0.56), Basis.from_scale(Vector3(0.06, 0.004, 0.022)), Color.WHITE
		)
	# Kuppelkamera.
	SurfaceKit.pebble(
		_kit.on(PartSet.GLOSS), Transform3D(Basis.IDENTITY, _kit.at(0.34, display - 0.09, 0.58)),
		Vector3(0.1, 0.075, 0.1), 2.0, FittingKit.GLOSS, 22, 12
	)
	var mirror: Transform3D = MirrorMesher.inside_place(_kit.plan)
	_kit.box(
		PartSet.PLASTIC, mirror * Vector3(0.0, 0.0, -0.017),
		Vector3(MirrorMesher.INSIDE_SIZE.x + 0.03, MirrorMesher.INSIDE_SIZE.y + 0.025, 0.03), 0.014,
		CabKit.BLACK, mirror.basis
	)
	ShapeKit.pipe(
		_kit.on(PartSet.PLASTIC),
		[mirror * Vector3(0.0, 0.05, -0.03), mirror * Vector3(0.0, 0.14, -0.03), _kit.at(0.1, display - 0.08, 0.5)], 0.008,
		8, CabKit.BLACK
	)


## Verkleidete Säulen neben der Frontscheibe, rechts mit Haltestange für den Einstieg.
func _add_pillars() -> void:
	var glass: Rect2 = _kit.plan.windscreen_area()
	var front: BodyPanel = _kit.plan.front
	for side: float in [-1.0, 1.0] as Array[float]:
		var path: PackedVector3Array = []
		for step: int in 9:
			var y: float = lerpf(glass.position.y, glass.end.y - 0.1, step / 8.0)
			path.append(front.point(front.at_x(side * 1.215), y, -BodyShape.LINING - 0.012))
		ShapeKit.pipe(_kit.on(PartSet.PLASTIC), path, 0.034, 12, CabKit.DASH)
	var bar: PackedVector3Array = []
	for step: int in 7:
		var y: float = lerpf(glass.position.y + 0.28, glass.position.y + 1.05, step / 6.0)
		var depth: float = 0.05 if step == 0 or step == 6 else 0.11
		bar.append(front.point(front.at_x(1.2), y, -BodyShape.LINING - depth))
	ShapeKit.pipe(_kit.on(PartSet.RAIL), bar, 0.015, 10, CabKit.YELLOW)
