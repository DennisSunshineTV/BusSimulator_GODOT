class_name DashboardMesher
extends RefCounted
## Armaturenbrett: Es umgreift den Fahrer und trägt Instrumentenhaube, Düsen und Lenksäule.

const _HALF: float = 0.6
## Querschnitt vor dem Fahrer: Station und Höhe, von unten vorn bis unter die Frontscheibe.
const _SECTION: PackedVector2Array = [
	Vector2(0.5, 0.04), Vector2(0.55, 0.34), Vector2(0.73, 0.49), Vector2(0.83, 0.56),
	Vector2(0.85, 0.615), Vector2(0.8, 0.665), Vector2(0.66, 0.705), Vector2(0.46, 0.735),
	Vector2(0.27, 0.715), Vector2(0.19, 0.6),
]
## So weit kommen dieselben Punkte an den Seiten auf den Fahrer zu.
const _WRAP: PackedFloat32Array = [0.3, 0.34, 0.32, 0.3, 0.295, 0.285, 0.22, 0.09, 0.0, 0.0]
## Anteil des Querschnitts unterhalb der Kante.
const _LOWER: float = 0.4
const _HOOD: Vector2 = Vector2(0.272, 0.25)
const _HOOD_BASE: float = 0.695
const _HOOD_FRONT: float = 0.81
const _HOOD_BACK: float = 0.43

var _kit: CabKit


static func build(kit: CabKit) -> void:
	var mesher: DashboardMesher = DashboardMesher.new()
	mesher._kit = kit
	mesher._add_body()
	mesher._add_hood()
	mesher._add_instruments()
	mesher._add_column()
	mesher._add_vents()
	mesher._add_windscreen_shelf()


## Punkt der Oberfläche; [param across] und [param along] laufen von 0 bis 1.
func _surface(across: float, along: float) -> Vector3:
	var x: float = lerpf(CabKit.LEFT, CabKit.RIGHT, across)
	var reach: float = smoothstep(0.4, 1.0, absf(x - CabKit.DRIVER_X) / _HALF)
	var bent: PackedVector3Array = []
	for index: int in _SECTION.size():
		bent.append(Vector3(_SECTION[index].x + _WRAP[index] * reach, _SECTION[index].y, 0.0))
	var spot: Vector3 = SurfaceKit.path_at(bent, along)
	return _kit.at(x, spot.y, spot.x)


func _add_body() -> void:
	var target: SurfaceBuilder = _kit.on(PartSet.PLASTIC)
	var columns: PackedFloat32Array = SurfaceKit.steps(30)
	var lower: PackedFloat32Array = []
	var upper: PackedFloat32Array = []
	for step: int in 9:
		lower.append(_LOWER * step / 8.0)
	for step: int in 19:
		upper.append(lerpf(_LOWER, 1.0, step / 18.0))
	SurfaceKit.grid(target, columns, lower, _surface, CabKit.DASH_LOW)
	SurfaceKit.grid(target, columns, upper, _surface, CabKit.DASH)
	# Schmale Zierleiste in der Wagenfarbe entlang der Kante.
	var line: PackedVector3Array = []
	for column: float in columns:
		line.append(_surface(column, _LOWER) + Vector3(0.0, 0.0, 0.001))
	ShapeKit.pipe(_kit.on(PartSet.CHROME), line, 0.0045, 6, _kit.plan.spec.accent.lightened(0.25))
	_add_end(1.0)


## Stirnseite zum Gang.
func _add_end(across: float) -> void:
	const STEPS: int = 24
	var shape: PackedVector2Array = []
	for step: int in STEPS + 1:
		var spot: Vector3 = _surface(across, step / float(STEPS))
		shape.append(Vector2(-spot.z, spot.y))
	# Von rechts gesehen läuft -z nach rechts.
	var place: Transform3D = Transform3D(
		Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3(CabKit.RIGHT, 0.0, 0.0)
	)
	_kit.on(PartSet.PLASTIC).add_polygon(shape, place, CabKit.DASH_LOW)


## Umriss der Haube; [param turn] läuft von der linken (1) zur rechten (0) Seite.
func _hood_outline(turn: float, scale: float) -> Vector2:
	var spot: Vector2 = SurfaceKit.superellipse(turn * PI, _HOOD * scale, 3.0)
	return Vector2(CabKit.DRIVER_X + spot.x, _HOOD_BASE + spot.y)


## Lage der Vorderkante: oben ragt sie als Blendschutz weiter heraus.
func _hood_front(height: float) -> float:
	return _HOOD_FRONT + 0.035 * smoothstep(_HOOD_BASE, _HOOD_BASE + _HOOD.y, height)


func _add_hood() -> void:
	var target: SurfaceBuilder = _kit.on(PartSet.PLASTIC)
	var columns: PackedFloat32Array = SurfaceKit.steps(28)
	# Außen: vom Rand nach hinten flach auslaufend.
	SurfaceKit.grid(
		target, columns, SurfaceKit.steps(8),
		func(column: float, row: float) -> Vector3:
			var spot: Vector2 = _hood_outline(1.0 - column, 1.0 - 0.1 * row * row)
			var fall: float = 1.0 - 0.72 * row * row
			var height: float = _HOOD_BASE - 0.03 + (spot.y - _HOOD_BASE + 0.03) * fall
			return _kit.at(spot.x, height, lerpf(_hood_front(spot.y), _HOOD_BACK, row)),
		CabKit.DASH
	)
	# Innen: mattschwarzer Schacht bis zu den Instrumenten.
	SurfaceKit.grid(
		target, columns, SurfaceKit.steps(3),
		func(column: float, row: float) -> Vector3:
			var spot: Vector2 = _hood_outline(column, 0.95 - 0.02 * row)
			return _kit.at(spot.x, spot.y, lerpf(_hood_front(spot.y), _HOOD_FRONT - 0.13, row)),
		CabKit.BLACK
	)
	var lip: PackedVector3Array = []
	for column: float in columns:
		var spot: Vector2 = _hood_outline(1.0 - column, 0.975)
		lip.append(_kit.at(spot.x, spot.y, _hood_front(spot.y)))
	ShapeKit.pipe(target, lip, 0.0085, 8, CabKit.PANEL)


## Bildschirm der Instrumente mit verchromten Ringen um beide Rundinstrumente.
func _add_instruments() -> void:
	const SIZE: Vector2 = Vector2(0.424, 0.1652)
	var center: Vector3 = _kit.at(CabKit.DRIVER_X, _HOOD_BASE + 0.108, _HOOD_FRONT - 0.08)
	var face: Transform3D = _kit.facing(center, 0.82)
	SurfaceKit.pebble(
		_kit.on(PartSet.PLASTIC), face.translated_local(Vector3(0.0, 0.0, -0.032)), Vector3(0.47, 0.215, 0.05),
		6.0, CabKit.BLACK, 24, 8
	)
	SwitchMesher.add_screen(_kit, face, SIZE, Rect2(0.0, 0.0, CabKit.CLUSTER_SHARE, 1.0))
	var scale: float = SIZE.x / (InstrumentPanel.SIZE.x * CabKit.CLUSTER_SHARE)
	for side: float in [-1.0, 1.0] as Array[float]:
		var ring: Transform3D = face.translated_local(
			Vector3(side * (SIZE.x * 0.5 - InstrumentPanel.DIAL_CENTER.x * scale), 0.0, 0.0)
		)
		var radius: float = InstrumentPanel.DIAL_RADIUS * scale
		ShapeKit.lathe(
			_kit.on(PartSet.CHROME), ring * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO),
			[
				Vector2(radius, 0.001), Vector2(radius + 0.001, 0.008), Vector2(radius + 0.004, 0.009),
				Vector2(radius + 0.007, 0.001),
			], 48, Color(0.5, 0.51, 0.53)
		)


## Verkleidete Lenksäule mit Blinker- und Wischerhebel.
func _add_column() -> void:
	var wheel: Transform3D = SteeringWheelMesher.place(_kit.plan)
	var target: SurfaceBuilder = _kit.on(PartSet.PLASTIC)
	SurfaceKit.grid(
		target, SurfaceKit.steps(24), SurfaceKit.steps(8),
		func(column: float, row: float) -> Vector3:
			var swell: float = lerpf(1.25, 0.86, smoothstep(0.0, 1.0, row))
			var spot: Vector2 = SurfaceKit.superellipse(column * TAU, Vector2(0.062, 0.055) * swell, 3.2)
			return wheel * Vector3(spot.x, lerpf(-0.44, -0.045, row), -spot.y),
		CabKit.PANEL
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		var root: Vector3 = wheel * Vector3(side * 0.045, -0.085, 0.0)
		var tip: Vector3 = wheel * Vector3(side * 0.2, -0.06, -0.012)
		ShapeKit.pipe(target, [root, root.lerp(tip, 0.6), tip], 0.0075, 8, CabKit.BLACK)
		var along: Vector3 = (tip - root).normalized()
		var grip: Basis = Basis(Vector3.UP.cross(along).normalized(), along, Vector3.UP.cross(along).normalized().cross(along))
		SurfaceKit.pebble(
			target, Transform3D(grip, tip - along * 0.02), Vector3(0.02, 0.075, 0.026), 3.0, CabKit.BLACK, 14, 8
		)
		ShapeKit.lathe(
			target, Transform3D(grip, tip + along * 0.019),
			[Vector2(0.0, 0.004), Vector2(0.008, 0.003), Vector2(0.01, 0.0)], 12, CabKit.DASH_LOW
		)


## Runde Luftdüsen außen auf dem Armaturenbrett und Schlitze unter der Scheibe.
func _add_vents() -> void:
	for x: float in [-1.09, -0.115] as Array[float]:
		var place: Transform3D = _kit.facing(_kit.at(x, 0.762, 0.62), 0.75)
		var axis: Transform3D = place * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		var target: SurfaceBuilder = _kit.on(PartSet.PLASTIC)
		ShapeKit.lathe(
			target, axis,
			[
				Vector2(0.0, 0.004), Vector2(0.034, 0.004), Vector2(0.036, 0.022), Vector2(0.041, 0.026),
				Vector2(0.048, 0.02), Vector2(0.054, -0.07),
			], 28, CabKit.PANEL
		)
		for slat: int in 4:
			var y: float = (slat - 1.5) * 0.0145
			var half: float = sqrt(maxf(0.0, 0.034 * 0.034 - y * y))
			target.add_box(
				place * Vector3(0.0, y, 0.016),
				place.basis * Basis.from_scale(Vector3(half, 0.0012, 0.006)), CabKit.DASH_LOW
			)
	for slot: int in 7:
		_kit.box(
			PartSet.PLASTIC, _kit.at(-1.05 + slot * 0.15, 0.728, 0.32), Vector3(0.12, 0.012, 0.018), 0.004,
			CabKit.BLACK
		)


## Niedrige Ablage unter der Frontscheibe neben dem Fahrerplatz.
func _add_windscreen_shelf() -> void:
	var sill: float = _kit.plan.windscreen_area().position.y - _kit.floor_y + 0.03
	var bottom: float = _kit.plan.spec.doors[0].bottom - _kit.floor_y
	var section: PackedVector3Array = [
		Vector3(0.49, bottom, 0.0), Vector3(0.495, lerpf(bottom, sill, 0.55), 0.0), Vector3(0.485, sill - 0.05, 0.0),
		Vector3(0.44, sill - 0.012, 0.0), Vector3(0.3, sill, 0.0), Vector3(0.17, sill - 0.004, 0.0),
		Vector3(0.12, sill - 0.05, 0.0),
	]
	SurfaceKit.grid(
		_kit.on(PartSet.PLASTIC), SurfaceKit.steps(22), SurfaceKit.steps(18),
		func(column: float, row: float) -> Vector3:
			var spot: Vector3 = SurfaceKit.path_at(section, row)
			return _kit.at(lerpf(CabKit.RIGHT - 0.01, 1.19, column), spot.y, spot.x),
		CabKit.DASH
	)
