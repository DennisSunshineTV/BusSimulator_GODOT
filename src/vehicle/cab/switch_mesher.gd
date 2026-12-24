class_name SwitchMesher
extends RefCounted
## Schalterfelder, Türtaster, Gangwahl, Bildschirme und Kontrollleuchten des Fahrerplatzes.

const _KEY_SIZE: Vector2 = Vector2(0.036, 0.05)
const _AMBER: Color = Color(1.0, 0.5, 0.04)
const _GREEN: Color = Color(0.1, 0.95, 0.25)
const _RED: Color = Color(1.0, 0.08, 0.04)
const _BLUE: Color = Color(0.25, 0.5, 1.0)

var _kit: CabKit


static func build(kit: CabKit) -> void:
	var mesher: SwitchMesher = SwitchMesher.new()
	mesher._kit = kit
	mesher._add_light_field()
	mesher._add_door_field()
	mesher._add_gear_field()
	mesher._add_computer()
	mesher._add_window_console()


## Leuchtende Bildfläche; [param uv] wählt den Ausschnitt des gemeinsamen Bildschirms.
static func add_screen(kit: CabKit, face: Transform3D, size: Vector2, uv: Rect2) -> void:
	var half: Vector2 = size * 0.5
	kit.on(PartSet.CLUSTER).add_quad(
		face * Vector3(-half.x, half.y, 0.0), face * Vector3(half.x, half.y, 0.0),
		face * Vector3(half.x, -half.y, 0.0), face * Vector3(-half.x, -half.y, 0.0), uv
	)


## Grundplatte eines Schalterfelds.
func _add_board(face: Transform3D, size: Vector2) -> void:
	_kit.box(PartSet.PLASTIC, face * Vector3(0.0, 0.0, -0.016), Vector3(size.x, size.y, 0.04), 0.012, CabKit.PANEL, face.basis)


## Kleine Leuchte; [param size] in der Ebene des Schalters.
func _add_pilot(
	face: Transform3D, spot: Vector2, size: Vector2, pilot: BusMaterials.Pilot, color: Color
) -> void:
	var half: Vector2 = size * 0.5
	var number: Rect2 = Rect2(float(pilot), 0.0, 0.0, 0.0)
	_kit.on(PartSet.PILOT).add_quad(
		face * Vector3(spot.x - half.x, spot.y + half.y, 0.0), face * Vector3(spot.x + half.x, spot.y + half.y, 0.0),
		face * Vector3(spot.x + half.x, spot.y - half.y, 0.0), face * Vector3(spot.x - half.x, spot.y - half.y, 0.0),
		number, color
	)


## Kippschalter mit Symbol und, wenn [param pilot] nicht negativ ist, Leuchtstreifen.
func _add_switch(
	face: Transform3D, spot: Vector2, symbol: SymbolSheet.Symbol, pilot: int = -1,
	color: Color = _GREEN, body: Color = CabKit.KEY
) -> void:
	var tilt: Basis = face.basis * Basis(Vector3.RIGHT, 0.09)
	var place: Vector3 = face * Vector3(spot.x, spot.y, 0.0085)
	_kit.box(PartSet.PLASTIC, face * Vector3(spot.x, spot.y, 0.0035), Vector3(_KEY_SIZE.x + 0.005, _KEY_SIZE.y + 0.005, 0.004), 0.0015, CabKit.BLACK, face.basis)
	_kit.box(PartSet.PLASTIC, place, Vector3(_KEY_SIZE.x, _KEY_SIZE.y, 0.011), 0.003, body, tilt)
	var top: Transform3D = Transform3D(tilt, place).translated_local(Vector3(0.0, 0.0, 0.0059))
	SymbolSheet.add(_kit.on(PartSet.SYMBOL_LIT), top.translated_local(Vector3(0.0, 0.005, 0.0)), 0.027, symbol)
	if pilot >= 0:
		_add_pilot(top, Vector2(0.0, -0.0175), Vector2(0.019, 0.0032), pilot as BusMaterials.Pilot, color)


## Links: Licht, Wischer, Heizung.
func _add_light_field() -> void:
	var face: Transform3D = _kit.facing(_kit.at(-1.02, 0.722, 0.83), 0.55)
	_add_board(face, Vector2(0.26, 0.15))
	var rows: Array[Array] = [
		[SymbolSheet.Symbol.FOG_LIGHT, SymbolSheet.Symbol.CABIN_LIGHT, SymbolSheet.Symbol.READING_LIGHT, SymbolSheet.Symbol.WIPER, SymbolSheet.Symbol.DEFROST],
		[SymbolSheet.Symbol.LOW_BEAM, SymbolSheet.Symbol.HIGH_BEAM, SymbolSheet.Symbol.MIRROR_HEATER, SymbolSheet.Symbol.FAN, SymbolSheet.Symbol.HEATER],
	]
	var pilots: Dictionary[SymbolSheet.Symbol, BusMaterials.Pilot] = {
		SymbolSheet.Symbol.LOW_BEAM: BusMaterials.Pilot.LOW_BEAM,
		SymbolSheet.Symbol.CABIN_LIGHT: BusMaterials.Pilot.CABIN_LIGHT,
		SymbolSheet.Symbol.WIPER: BusMaterials.Pilot.WIPER,
	}
	for row: int in 2:
		for column: int in 5:
			var symbol: SymbolSheet.Symbol = rows[row][column]
			var pilot: int = pilots[symbol] if pilots.has(symbol) else -1
			_add_switch(face, Vector2((column - 2.0) * 0.0475, 0.031 - row * 0.062), symbol, pilot)


## Rechts: Türen, Haltestellenbremse, Absenkung, Warnblinker.
func _add_door_field() -> void:
	var face: Transform3D = _kit.facing(_kit.at(-0.215, 0.722, 0.83), 0.55)
	_add_board(face, Vector2(0.26, 0.15))
	var doors: int = _kit.plan.spec.doors.size()
	for door: int in doors:
		var spot: Vector2 = Vector2((door - (doors - 1) * 0.5) * 0.0475, 0.031)
		_add_switch(
			face, spot, (SymbolSheet.Symbol.DOOR_1 + door) as SymbolSheet.Symbol,
			BusMaterials.Pilot.DOOR_1 + door, _GREEN, Color(0.035, 0.085, 0.05)
		)
	var lower: Array[Array] = [
		[SymbolSheet.Symbol.DOORS, BusMaterials.Pilot.ALL_DOORS, _GREEN, Color(0.035, 0.085, 0.05)],
		[SymbolSheet.Symbol.STOP_BRAKE, BusMaterials.Pilot.STOP_BRAKE, _AMBER, CabKit.KEY],
		[SymbolSheet.Symbol.KNEEL, BusMaterials.Pilot.KNEEL, _BLUE, CabKit.KEY],
		[SymbolSheet.Symbol.RAMP, -1, _GREEN, CabKit.KEY],
		[SymbolSheet.Symbol.HAZARD, BusMaterials.Pilot.HAZARD, _RED, Color(0.3, 0.02, 0.02)],
	]
	for column: int in lower.size():
		var symbol: SymbolSheet.Symbol = lower[column][0]
		var pilot: int = lower[column][1]
		var light: Color = lower[column][2]
		var body: Color = lower[column][3]
		_add_switch(face, Vector2((column - 2.0) * 0.0475, -0.031), symbol, pilot, light, body)


## Gangwahltasten und Startknopf neben dem Lenkrad.
func _add_gear_field() -> void:
	var face: Transform3D = _kit.facing(_kit.at(-0.2, 0.668, 1.0), 0.45)
	_add_board(face, Vector2(0.23, 0.075))
	var gears: Array[Array] = [
		[SymbolSheet.Symbol.REVERSE, BusMaterials.Pilot.REVERSE],
		[SymbolSheet.Symbol.NEUTRAL, BusMaterials.Pilot.NEUTRAL],
		[SymbolSheet.Symbol.DRIVE, BusMaterials.Pilot.DRIVE],
	]
	for index: int in gears.size():
		var symbol: SymbolSheet.Symbol = gears[index][0]
		var pilot: int = gears[index][1]
		_add_switch(face, Vector2(-0.082 + index * 0.0475, 0.0), symbol, pilot, _AMBER)
	var knob: Transform3D = face.translated_local(Vector3(0.08, 0.0, 0.004))
	ShapeKit.lathe(
		_kit.on(PartSet.CHROME), knob * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO),
		[Vector2(0.0, 0.01), Vector2(0.021, 0.01), Vector2(0.024, 0.008), Vector2(0.026, 0.0)], 28,
		Color(0.32, 0.33, 0.35)
	)
	SymbolSheet.add(
		_kit.on(PartSet.SYMBOL_LIT), knob.translated_local(Vector3(0.0, 0.0, 0.0105)), 0.032, SymbolSheet.Symbol.START
	)


## Bordrechner auf einem Fuß, zum Fahrer gedreht, daneben der Hörer.
func _add_computer() -> void:
	const SIZE: Vector2 = Vector2(0.222, 0.15)
	var face: Transform3D = _kit.facing(_kit.at(-0.205, 0.905, 0.655), 0.86)
	_kit.box(
		PartSet.PLASTIC, face * Vector3(0.0, 0.0, -0.021), Vector3(SIZE.x + 0.03, SIZE.y + 0.03, 0.036), 0.012,
		CabKit.BLACK, face.basis
	)
	add_screen(
		_kit, face, SIZE, Rect2(CabKit.CLUSTER_SHARE, 0.0, 1.0 - CabKit.CLUSTER_SHARE, 1.0)
	)
	var foot: Vector3 = _kit.at(-0.205, 0.7, 0.56)
	ShapeKit.pipe(
		_kit.on(PartSet.PLASTIC), [face * Vector3(0.0, -0.02, -0.04), foot.lerp(face * Vector3(0.0, -0.05, -0.05), 0.4), foot], 0.024, 12, CabKit.PANEL
	)
	# Hörer in seiner Halterung an der Seite des Rechners.
	var cradle: Transform3D = face.translated_local(Vector3(0.162, -0.012, -0.022))
	_kit.box(PartSet.PLASTIC, cradle * Vector3(0.0, 0.0, 0.0), Vector3(0.04, 0.13, 0.022), 0.008, CabKit.PANEL, cradle.basis)
	SurfaceKit.pebble(
		_kit.on(PartSet.PLASTIC), cradle.translated_local(Vector3(0.0, 0.0, 0.018)), Vector3(0.034, 0.17, 0.024), 3.0,
		CabKit.BLACK, 16, 10
	)
	for end: float in [-1.0, 1.0] as Array[float]:
		SurfaceKit.pebble(
			_kit.on(PartSet.PLASTIC), cradle.translated_local(Vector3(0.0, end * 0.068, 0.02)),
			Vector3(0.044, 0.044, 0.036), 2.6, CabKit.BLACK, 16, 8
		)


## Konsole unter dem Fahrerfenster: Feststellbremse, Spiegelverstellung, Ablage.
func _add_window_console() -> void:
	SurfaceKit.pebble(
		_kit.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, _kit.at(-1.1, 0.47, 1.36)), Vector3(0.23, 0.2, 0.92), 6.0,
		CabKit.DASH, 28, 12
	)
	var top: Transform3D = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), _kit.at(-1.09, 0.571, 1.2))
	_kit.box(PartSet.PLASTIC, top.origin, Vector3(0.12, 0.012, 0.34), 0.005, CabKit.PANEL)
	var lever: Transform3D = Transform3D(Basis(Vector3.RIGHT, 0.2), _kit.at(-1.09, 0.575, 1.12))
	ShapeKit.lathe(
		_kit.on(PartSet.CHROME), lever,
		[Vector2(0.0075, 0.075), Vector2(0.0075, 0.012), Vector2(0.022, 0.008), Vector2(0.026, 0.0)], 18,
		CabKit.STEEL
	)
	SurfaceKit.pebble(
		_kit.on(PartSet.PLASTIC), lever.translated_local(Vector3(0.0, 0.088, 0.0)), Vector3(0.036, 0.046, 0.036), 3.0,
		Color(0.55, 0.025, 0.02), 18, 10
	)
	SymbolSheet.add(
		_kit.on(PartSet.SYMBOL_LIT), top.translated_local(Vector3(0.0, 0.0, 0.0065)), 0.03, SymbolSheet.Symbol.PARKING
	)
	_add_pilot(top.translated_local(Vector3(0.0, -0.024, 0.0066)), Vector2.ZERO, Vector2(0.02, 0.0035), BusMaterials.Pilot.PARKING, _RED)
	# Kreuzknopf für die Spiegel.
	var joystick: Transform3D = Transform3D(Basis.IDENTITY, _kit.at(-1.09, 0.577, 1.31))
	ShapeKit.lathe(
		_kit.on(PartSet.PLASTIC), joystick,
		[Vector2(0.0, 0.016), Vector2(0.009, 0.015), Vector2(0.011, 0.007), Vector2(0.019, 0.004), Vector2(0.02, 0.0)],
		20, CabKit.BLACK
	)
	SymbolSheet.add(
		_kit.on(PartSet.SYMBOL_LIT), top.translated_local(Vector3(0.0, -0.077, 0.0065)), 0.024, SymbolSheet.Symbol.MIRROR
	)
	# Becher in der Ablage: Auch Fahrer trinken Kaffee.
	ShapeKit.lathe(
		_kit.on(PartSet.CHROME), Transform3D(Basis.IDENTITY, _kit.at(-1.1, 0.55, 1.58)),
		[Vector2(0.0, 0.15), Vector2(0.03, 0.15), Vector2(0.036, 0.138), Vector2(0.037, 0.12), Vector2(0.034, 0.0)],
		24, Color(0.12, 0.2, 0.3)
	)
