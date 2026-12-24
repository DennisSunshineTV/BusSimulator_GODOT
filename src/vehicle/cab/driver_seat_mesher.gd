class_name DriverSeatMesher
extends RefCounted
## Luftgefederter Fahrersitz mit Seitenwangen, Armlehnen und Gurt.

const _STATION: float = 1.62
const _RECLINE: float = deg_to_rad(12.0)

var _kit: CabKit


static func build(kit: CabKit) -> void:
	var mesher: DriverSeatMesher = DriverSeatMesher.new()
	mesher._kit = kit
	mesher._add_base()
	mesher._add_cushions()
	mesher._add_armrests()
	mesher._add_belt()


func _x(offset: float) -> float:
	return CabKit.DRIVER_X + offset


func _back(offset: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, _RECLINE), _kit.at(_x(offset.x), offset.y, _STATION + offset.z))


## Sockel mit Faltenbalg der Luftfederung.
func _add_base() -> void:
	_kit.box(PartSet.PLASTIC, _kit.at(_x(0.0), 0.04, _STATION), Vector3(0.44, 0.08, 0.5), 0.02, CabKit.PANEL)
	SurfaceKit.grid(
		_kit.on(PartSet.RUBBER), SurfaceKit.steps(32), SurfaceKit.steps(28),
		func(column: float, row: float) -> Vector3:
			var fold: float = 0.014 * absf(fposmod(row * 7.0, 2.0) - 1.0)
			var spot: Vector2 = SurfaceKit.superellipse(
				column * TAU, Vector2(0.185 + fold, 0.195 + fold), 5.0
			)
			return _kit.at(_x(spot.x), 0.08 + row * 0.23, _STATION - spot.y),
		CabKit.BLACK
	)
	_kit.box(PartSet.PLASTIC, _kit.at(_x(0.0), 0.335, _STATION), Vector3(0.46, 0.055, 0.48), 0.02, CabKit.PANEL)
	for knob: int in 3:
		ShapeKit.lathe(
			_kit.on(PartSet.PLASTIC),
			Transform3D(Basis(Vector3.BACK, -PI * 0.5), _kit.at(_x(0.23), 0.335, _STATION - 0.12 + knob * 0.09)),
			[Vector2(0.0, 0.022), Vector2(0.014, 0.021), Vector2(0.018, 0.0)], 14, CabKit.BLACK
		)


func _add_cushions() -> void:
	# Sitzfläche: dasselbe Polster, auf den Rücken gelegt.
	var flat: Basis = Basis(Vector3.RIGHT, PI * 0.5 + 0.09)
	SeatMesher.cushion(_kit.on(PartSet.FABRIC), Transform3D(flat, _kit.at(_x(0.0), 0.435, _STATION - 0.03)), Vector3(0.52, 0.52, 0.15), 0.035, 0.06, 36, 16)
	SeatMesher.cushion(_kit.on(PartSet.FABRIC), _back(Vector3(0.0, 0.79, 0.25)), Vector3(0.5, 0.68, 0.14), 0.05, 0.12, 36, 16)
	SeatMesher.cushion(_kit.on(PartSet.FABRIC), _back(Vector3(0.0, 1.225, 0.335)), Vector3(0.29, 0.2, 0.1), 0.02, 0.15, 30, 12)
	for side: float in [-1.0, 1.0] as Array[float]:
		var post: Transform3D = _back(Vector3(side * 0.07, 1.11, 0.32))
		_kit.on(PartSet.CHROME).add_tube(
			post * Vector3(0.0, -0.06, 0.0), post * Vector3(0.0, 0.08, 0.0), 0.006, 0.006, 8, CabKit.STEEL
		)
	# Rückenschale.
	SurfaceKit.pebble(
		_kit.on(PartSet.PLASTIC), _back(Vector3(0.0, 0.77, 0.315)), Vector3(0.44, 0.62, 0.08), 5.0, CabKit.PANEL
	)


func _add_armrests() -> void:
	for side: float in [-1.0, 1.0] as Array[float]:
		var root: Vector3 = _kit.at(_x(side * 0.275), 0.68, _STATION + 0.2)
		SurfaceKit.pebble(
			_kit.on(PartSet.SOFT), Transform3D(Basis(Vector3.RIGHT, 0.04), root + Vector3(0.0, 0.0, -0.13)),
			Vector3(0.055, 0.05, 0.33), 4.0, CabKit.BLACK, 16, 8
		)
		ShapeKit.lathe(
			_kit.on(PartSet.PLASTIC), Transform3D(Basis(Vector3.BACK, -side * PI * 0.5), root - Vector3(side * 0.028, 0.0, 0.0)),
			[Vector2(0.0, 0.034), Vector2(0.03, 0.033), Vector2(0.034, 0.02), Vector2(0.034, -0.02)], 18,
			CabKit.PANEL
		)


## Dreipunktgurt: vom Holm quer herab zum Schloss, dazu der Beckengurt.
func _add_belt() -> void:
	const WIDTH: float = 0.046
	var shoulder: Vector3 = _kit.at(_x(-0.22), 1.13, _STATION + 0.33)
	var low: Vector3 = _kit.at(_x(-0.262), 0.44, _STATION + 0.16)
	SurfaceKit.grid(
		_kit.on(PartSet.PLASTIC), SurfaceKit.steps(1), SurfaceKit.steps(10),
		func(column: float, row: float) -> Vector3:
			var spot: Vector3 = low.lerp(shoulder, row) + Vector3(0.0, 0.0, -0.05 * sin(row * PI))
			return spot + Vector3((column - 0.5) * WIDTH * 0.35, 0.0, (0.5 - column) * WIDTH),
		CabKit.DASH_LOW
	)
	_kit.box(PartSet.PLASTIC, _kit.at(_x(-0.235), 1.15, _STATION + 0.34), Vector3(0.05, 0.06, 0.05), 0.012, CabKit.BLACK)
	_kit.box(
		PartSet.PLASTIC, _kit.at(_x(0.262), 0.49, _STATION + 0.12), Vector3(0.024, 0.11, 0.045), 0.008,
		CabKit.BLACK, Basis(Vector3.RIGHT, -0.4)
	)
	_kit.box(
		PartSet.PLASTIC, _kit.at(_x(0.262), 0.54, _STATION + 0.1), Vector3(0.018, 0.02, 0.03), 0.004,
		Color(0.7, 0.03, 0.02), Basis(Vector3.RIGHT, -0.4)
	)
