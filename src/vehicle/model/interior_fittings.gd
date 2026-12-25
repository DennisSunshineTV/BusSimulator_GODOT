class_name InteriorFittings
extends RefCounted
## Ausstattung des Fahrgastraums im Stadtbus: Heizleisten, Entwerter, Nothämmer, Schilder,
## Mehrzweckfläche, Klapprampe, Dachluken und Kameras.

## So weit vor der zweiten Tür endet das Lehnpolster der Mehrzweckfläche.
const BACKREST_REACH: float = 0.66
const _RED: Color = Color(0.62, 0.02, 0.02)
const _WALL_X: float = 1.205

var _plan: BodyPlan
var _spec: BusSpec
var _parts: PartSet
var _ceiling: float


static func build(plan: BodyPlan, parts: PartSet, ceiling: float) -> void:
	var fittings: InteriorFittings = InteriorFittings.new()
	fittings._plan = plan
	fittings._spec = plan.spec
	fittings._parts = parts
	fittings._ceiling = ceiling
	for side: float in [-1.0, 1.0] as Array[float]:
		fittings._add_heater(side)
		fittings._add_hammers(side)
	for number: int in plan.spec.doors.size():
		var door: BusSpec.Door = plan.spec.doors[number]
		if plan.spec.segment_of(door.station) == plan.index:
			fittings._add_door_fittings(door, number)
			if number == 1:
				fittings._add_open_area(door)
	fittings._add_ceiling_fittings()


func _at(x: float, height: float, station: float) -> Vector3:
	return Vector3(x, _spec.floor_height + height, _plan.z(station))


## Freie Abschnitte einer Wand zwischen Türen und Radkästen.
func _free_stretches(side: float) -> Array[Vector2]:
	var blocked: Array[Vector2] = []
	var reach: float = _spec.wheel_radius + BodyPlan.ARCH_GAP + 0.08
	for axle: BusSpec.Axle in _plan.segment.axles:
		blocked.append(Vector2(axle.station - reach, axle.station + reach))
	if side > 0.0:
		for door: BusSpec.Door in _plan.doors():
			blocked.append(Vector2(door.station - door.width * 0.5 - 0.12, door.station + door.width * 0.5 + 0.12))
	blocked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var result: Array[Vector2] = []
	var from: float = _plan.segment.front + (2.15 if _plan.is_first() else 0.12)
	var end: float = _plan.segment.back - (1.3 if _plan.is_last() else 0.12)
	blocked.append(Vector2(end, INF))
	for gap: Vector2 in blocked:
		if minf(gap.x, end) - from > 0.35:
			result.append(Vector2(from, minf(gap.x, end)))
		from = maxf(from, gap.y)
	return result


## Heizleiste am Boden und Sims unter den Fenstern.
func _add_heater(side: float) -> void:
	for stretch: Vector2 in _free_stretches(side):
		var middle: float = (stretch.x + stretch.y) * 0.5
		var length: float = stretch.y - stretch.x
		ShapeKit.rounded_box(
			_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, _at(side * (_WALL_X - 0.045), 0.1, middle)),
			Vector3(0.1, 0.15, length), 0.03, InteriorMesher.WALL_LOW, 3
		)
		for slat: int in 2:
			_parts.on(PartSet.PLASTIC).add_box(
				_at(side * (_WALL_X - 0.0955), 0.085 + slat * 0.03, middle),
				Basis.from_scale(Vector3(0.0015, 0.005, length * 0.5 - 0.06)), InteriorMesher.DARK
			)


## Nothämmer an den Fenstersäulen mit Hinweis auf der Scheibe.
func _add_hammers(side: float) -> void:
	var panel: BodyPanel = _plan.left if side < 0.0 else _plan.right
	var number: int = 0
	for window: Rect2 in _plan.windows(panel):
		if window.size.x < 0.9 or panel.station_of(window.get_center().x) < 2.1:
			continue
		number += 1
		if number % 2 == 0:
			continue
		var spot: Transform3D = panel.frame(window.end.x + 0.05, _spec.window_top - 0.28, -BodyShape.LINING)
		var place: Transform3D = Transform3D(Basis(-spot.basis.x, spot.basis.y, -spot.basis.z), spot.origin)
		ShapeKit.rounded_box(
			_parts.on(PartSet.PLASTIC), place.translated_local(Vector3(0.0, 0.0, 0.012)), Vector3(0.062, 0.19, 0.026),
			0.008, InteriorMesher.DARK
		)
		_parts.on(PartSet.PLASTIC).add_tube(
			place * Vector3(0.0, -0.075, 0.03), place * Vector3(0.0, 0.055, 0.03), 0.009, 0.009, 8, _RED
		)
		_parts.on(PartSet.CHROME).add_tube(
			place * Vector3(-0.03, 0.062, 0.03), place * Vector3(0.03, 0.062, 0.03), 0.009, 0.006, 8, Color(0.6, 0.6, 0.6)
		)
		var glass: Transform3D = panel.frame(window.get_center().x, window.end.y - 0.08, -0.012)
		SymbolSheet.add(
			_parts.on(PartSet.SYMBOL),
			Transform3D(Basis(-glass.basis.x, glass.basis.y, -glass.basis.z), glass.origin), 0.075,
			SymbolSheet.Symbol.BREAK_GLASS
		)


## Entwerter, Nothahn und Schilder an einer Tür.
func _add_door_fittings(door: BusSpec.Door, number: int) -> void:
	const COVER: Vector2 = Vector2(0.15, 0.17)
	var height: float = _spec.window_top + 0.045
	var wall: float = BodyShape.HALF_WIDTH - _plan.shape.inset(height + COVER.y * 0.5) - 0.02
	# Verkleidung des Türantriebs.
	ShapeKit.rounded_box(
		_parts.on(PartSet.PLASTIC),
		Transform3D(Basis.IDENTITY, Vector3(wall - COVER.x * 0.5, height, _plan.z(door.station))),
		Vector3(COVER.x, COVER.y, door.width + 0.24), 0.035, InteriorMesher.WALL_HIGH, 3
	)
	var sign_place: Transform3D = Transform3D(
		Basis(Vector3.UP, -PI * 0.5), Vector3(wall - COVER.x - 0.0015, height, _plan.z(door.station))
	)
	SymbolSheet.add(_parts.on(PartSet.SYMBOL), sign_place.translated_local(Vector3(-0.38, 0.0, 0.0)), 0.1, SymbolSheet.Symbol.EXIT)
	SymbolSheet.add(_parts.on(PartSet.SYMBOL), sign_place, 0.075, SymbolSheet.Symbol.PLEASE_HOLD)
	ShapeKit.rounded_box(
		_parts.on(PartSet.PLASTIC), sign_place.translated_local(Vector3(0.4, 0.0, 0.006)), Vector3(0.09, 0.09, 0.02), 0.008, _RED
	)
	_parts.on(PartSet.PLASTIC).add_box(
		sign_place * Vector3(0.4, 0.0, 0.022), sign_place.basis * Basis.from_scale(Vector3(0.03, 0.008, 0.008)), InteriorMesher.WALL_HIGH
	)
	if number > 2:
		return
	var station: float = door.station + door.width * 0.5 + 0.075
	_add_validator(_at(0.56, 1.02, station - 0.075))


## Fahrscheinentwerter an der Haltestange neben der Tür, dem Einsteigenden zugewandt.
func _add_validator(place: Vector3) -> void:
	ShapeKit.rounded_box(
		_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, place), Vector3(0.11, 0.2, 0.09), 0.02, _spec.accent.lightened(0.1)
	)
	var face: Transform3D = Transform3D(Basis(Vector3.UP, PI) , place + Vector3(0.0, 0.0, -0.0455))
	_parts.on(PartSet.PLASTIC).add_box(face * Vector3(0.0, -0.05, 0.0), Basis.from_scale(Vector3(0.035, 0.004, 0.004)), InteriorMesher.DARK)
	ShapeKit.rounded_box(
		_parts.on(PartSet.GLOSS), face.translated_local(Vector3(0.0, 0.045, -0.002)), Vector3(0.08, 0.055, 0.008), 0.004, FittingKit.GLOSS
	)
	SymbolSheet.add(
		_parts.on(PartSet.SYMBOL), face.translated_local(Vector3(0.0, 0.045, 0.0032)), 0.042, SymbolSheet.Symbol.TICKET
	)


## Mehrzweckfläche gegenüber der zweiten Tür und die Klapprampe im Boden davor.
func _add_open_area(door: BusSpec.Door) -> void:
	var wall: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5), _at(-_WALL_X + 0.006, 0.52, door.station))
	for index: int in 2:
		SymbolSheet.add(
			_parts.on(PartSet.SYMBOL), wall.translated_local(Vector3(-0.1 + index * 0.2, 0.0, 0.0)), 0.16,
			SymbolSheet.Symbol.PRAM if index == 0 else SymbolSheet.Symbol.WHEELCHAIR
		)
	# Lehnpolster für Rollstuhlfahrende, entgegen der Fahrtrichtung.
	var rest: Vector3 = _at(-0.92, 0.95, door.station - 0.72)
	SurfaceKit.pebble(
		_parts.on(PartSet.FABRIC), Transform3D(Basis.IDENTITY, rest), Vector3(0.4, 0.62, 0.09), 5.0, Color.WHITE, 24, 10
	)
	ShapeKit.rounded_box(
		_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, rest + Vector3(0.0, -0.1, -0.055)), Vector3(0.44, 0.86, 0.035), 0.015, InteriorMesher.WALL_LOW
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		_parts.on(PartSet.RAIL).add_tube(
			_at(-0.92 + side * 0.2, 0.0, door.station - 0.78), _at(-0.92 + side * 0.2, 1.36, door.station - 0.78), 0.016,
			0.016, 10, InteriorMesher.RAIL
		)
	var rail: PackedVector3Array = [
		_at(-_WALL_X + 0.02, 0.86, door.station - 0.6), _at(-_WALL_X + 0.09, 0.86, door.station - 0.55),
		_at(-_WALL_X + 0.09, 0.86, door.station + 0.55), _at(-_WALL_X + 0.02, 0.86, door.station + 0.6),
	]
	ShapeKit.pipe(_parts.on(PartSet.RAIL), ShapeKit.rounded_path(rail, 0.05), 0.014, 10, InteriorMesher.RAIL)
	# Klapprampe: abgesetzte Platte mit Griffmulde und gelbem Rand.
	var plate: Vector3 = _at(0.76, 0.003, door.station)
	_parts.on(PartSet.FLOOR).add_box(plate, Basis.from_scale(Vector3(0.38, 0.003, 0.42)), Color(0.27, 0.28, 0.3))
	for edge: float in [-1.0, 1.0] as Array[float]:
		_parts.on(PartSet.RAIL).add_box(
			plate + Vector3(0.0, 0.0008, edge * 0.42), Basis.from_scale(Vector3(0.38, 0.003, 0.012)), InteriorMesher.RAIL
		)
	_parts.on(PartSet.RAIL).add_box(plate + Vector3(-0.38, 0.0008, 0.0), Basis.from_scale(Vector3(0.012, 0.003, 0.42)), InteriorMesher.RAIL)
	_parts.on(PartSet.CHROME).add_box(plate + Vector3(-0.3, 0.003, 0.0), Basis.from_scale(Vector3(0.012, 0.002, 0.05)), Color(0.5, 0.5, 0.5))
	var ground: Transform3D = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), _at(-0.62, 0.004, door.station))
	SymbolSheet.add(_parts.on(PartSet.SYMBOL), ground.rotated_local(Vector3.BACK, PI * 0.5), 0.46, SymbolSheet.Symbol.WHEELCHAIR, Color(0.8, 0.85, 0.9, 0.85))


## Notluken, Lautsprecher und Kameras in der Decke.
func _add_ceiling_fittings() -> void:
	var from: float = _plan.segment.front + (2.6 if _plan.is_first() else 0.8)
	var to: float = _plan.segment.back - 1.0
	var target: SurfaceBuilder = _parts.on(PartSet.PLASTIC)
	for share: float in [0.3, 0.8] as Array[float]:
		var center: Vector3 = Vector3(0.0, _ceiling - 0.004, _plan.z(lerpf(from, to, share)))
		ShapeKit.rounded_box(target, Transform3D(Basis.IDENTITY, center), Vector3(0.74, 0.03, 0.74), 0.014, InteriorMesher.WALL_HIGH, 2)
		ShapeKit.rounded_box(
			target, Transform3D(Basis.IDENTITY, center + Vector3(0.0, -0.012, 0.0)), Vector3(0.6, 0.012, 0.6), 0.005,
			Color(0.8, 0.81, 0.8)
		)
		ShapeKit.rounded_box(
			target, Transform3D(Basis.IDENTITY, center + Vector3(0.0, -0.028, 0.2)), Vector3(0.16, 0.022, 0.03), 0.008, _RED
		)
	for share: float in [0.05, 0.55] as Array[float]:
		var spot: Vector3 = Vector3(0.0, _ceiling - 0.004, _plan.z(lerpf(from, to, share)))
		SurfaceKit.pebble(
			_parts.on(PartSet.GLOSS), Transform3D(Basis.IDENTITY, spot), Vector3(0.12, 0.1, 0.12), 2.0, FittingKit.GLOSS, 20, 10
		)
		ShapeKit.lathe(
			target, Transform3D(Basis(Vector3.RIGHT, PI), spot + Vector3(0.0, 0.004, 0.0)),
			[Vector2(0.058, 0.012), Vector2(0.072, 0.012), Vector2(0.082, 0.0)], 24, InteriorMesher.WALL_HIGH
		)
	# Lautsprecher: gelochte Felder neben den Lichtbändern.
	var station: float = from + 0.9
	while station < to:
		for side: float in [-1.0, 1.0] as Array[float]:
			for hole: int in 21:
				var turn: float = hole * 2.39996
				var spread: float = 0.012 * sqrt(float(hole))
				ShapeKit.disc(
					target,
					Transform3D(
						Basis(Vector3.RIGHT, PI * 0.5),
						Vector3(side * 0.42 + cos(turn) * spread, _ceiling - 0.0015, _plan.z(station) + sin(turn) * spread)
					), 0.0042, 6, InteriorMesher.DARK
				)
		station += 2.4
