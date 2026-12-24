class_name StreetThings
extends ThingMesher
## Gegenstände an Straßen, Wegen und Tankstellen.

const _BASALT: Color = Color(0.4, 0.4, 0.4)
const _TUFF: Color = Color(0.62, 0.57, 0.47)
const _SANDSTONE: Color = Color(0.62, 0.48, 0.4)
const _STONES: Array[Color] = [_BASALT, _TUFF, _SANDSTONE, Color(0.55, 0.55, 0.54)]
const _YELLOW: Color = Color(0.86, 0.62, 0.03)


func add(kind: Fixture.Kind, look: int) -> void:
	match kind:
		Fixture.Kind.BASKET:
			_add_basket(look)
		Fixture.Kind.POST_BOX:
			_add_post_box()
		Fixture.Kind.GLASS_BANK:
			_add_glass_bank()
		Fixture.Kind.INFO_BOARD:
			_add_info_board(look)
		Fixture.Kind.GUIDE_POST:
			_add_guide_post(look)
		Fixture.Kind.PICNIC_TABLE:
			_add_picnic_table()
		Fixture.Kind.CROSS:
			_add_cross(_STONES[look])
		Fixture.Kind.SHRINE:
			_add_shrine(look)
		Fixture.Kind.HIDE:
			_add_hide()
		Fixture.Kind.MEMORIAL:
			_add_memorial(_STONES[look])
		Fixture.Kind.VENDING:
			_add_vending(look)
		Fixture.Kind.FOUNTAIN:
			_add_fountain(_STONES[look])
		Fixture.Kind.CHARGER:
			_add_charger()
		Fixture.Kind.PHONE:
			_add_phone()
		Fixture.Kind.PUMP:
			_add_pump(look)
		Fixture.Kind.SILO:
			_add_silo()


func _add_basket(look: int) -> void:
	var color: Color = [
		Color(0.12, 0.27, 0.18), Color(0.3, 0.31, 0.32), Color(0.12, 0.27, 0.18), Color(0.22, 0.2, 0.18)
	][look]
	tube(Vector3(0.0, -0.2, 0.0), Vector3(0.0, 1.08, 0.0), 0.03, STEEL, 8)
	at = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.2))
	cone(Vector3(0.0, 0.42, 0.0), 0.5, 0.145, 0.175, color, 12, false)
	tube(Vector3(0.0, 0.91, 0.0), Vector3(0.0, 0.94, 0.0), 0.185, color * 0.8, 12)
	disc(Vector3(0.0, 0.86, 0.0), 0.17, Vector3.UP, DARK, 12)
	disc(Vector3(0.0, 0.42, 0.0), 0.145, Vector3.DOWN, color * 0.6, 12)


func _add_post_box() -> void:
	tube(Vector3(0.0, -0.2, 0.0), Vector3(0.0, 0.85, 0.0), 0.045, STEEL, 8)
	box(Vector3(0.0, 1.16, 0.0), Vector3(0.21, 0.31, 0.165), _YELLOW)
	box(Vector3(0.0, 1.49, 0.01), Vector3(0.22, 0.02, 0.185), _YELLOW * 0.94)
	panel(Vector2(0.32, 0.035), Vector3(0.0, 1.38, 0.168), Vector3.BACK, DARK)
	panel(Vector2(0.2, 0.14), Vector3(0.0, 1.16, 0.168), Vector3.BACK, WHITE)
	for line: int in 4:
		panel(Vector2(0.15, 0.01), Vector3(0.0, 1.205 - line * 0.028, 0.17), Vector3.BACK, Color(0.25, 0.25, 0.25))


## Drei Glascontainer nebeneinander: weiß, grün, braun.
func _add_glass_bank() -> void:
	const LABELS: Array[Color] = [
		Color(0.85, 0.85, 0.83), Color(0.12, 0.42, 0.2), Color(0.36, 0.2, 0.1)
	]
	var body: Color = Color(0.3, 0.36, 0.34)
	for number: int in 3:
		at = Transform3D(Basis.IDENTITY, Vector3((number - 1) * 1.72, 0.0, random.randf_range(-0.05, 0.05)))
		box(Vector3(0.0, 0.06, 0.0), Vector3(0.68, 0.06, 0.55), DARK)
		box(Vector3(0.0, 0.62, 0.0), Vector3(0.76, 0.52, 0.62), body)
		taper(Vector2(0.76, 0.62), Vector2(0.56, 0.4), 1.14, 1.5, body * 0.94)
		tube(Vector3(-0.16, 1.5, 0.0), Vector3(0.0, 1.66, 0.0), 0.018, STEEL)
		tube(Vector3(0.16, 1.5, 0.0), Vector3(0.0, 1.66, 0.0), 0.018, STEEL)
		for side: float in [-0.36, 0.36] as Array[float]:
			disc(Vector3(side, 0.92, 0.624), 0.125, Vector3.BACK, STEEL, 14)
			disc(Vector3(side, 0.92, 0.628), 0.1, Vector3.BACK, Color(0.02, 0.02, 0.02), 14)
		panel(Vector2(0.95, 0.3), Vector3(0.0, 0.5, 0.624), Vector3.BACK, LABELS[number])


func _add_info_board(look: int) -> void:
	for side: float in [-0.88, 0.88] as Array[float]:
		timber(Vector3(side, 0.95, 0.0), Vector3(0.06, 1.15, 0.06))
	timber(Vector3(0.0, 1.42, 0.0), Vector3(0.82, 0.55, 0.025), 0.8)
	var paper: Vector3 = Vector3(0.0, 1.42, 0.028)
	panel(Vector2(1.5, 0.98), paper, Vector3.BACK, Color(0.83, 0.84, 0.75))
	# Wanderkarte: Wald, Felder, Wege und eine Textspalte.
	for patch: int in 7:
		var shape: PackedVector2Array = []
		var middle: Vector2 = Vector2(random.randf_range(-0.6, 0.12), random.randf_range(-0.32, 0.32))
		for corner: int in 7:
			shape.append(middle + Vector2.from_angle(TAU * corner / 7.0) * random.randf_range(0.06, 0.13))
		var tone: Color = Color(0.35, 0.5, 0.28) if patch % 2 == 0 else Color(0.78, 0.72, 0.46)
		plate(shape, paper + Vector3(0.0, 0.0, 0.002), Vector3.BACK, tone)
	for path: int in 3:
		var from: Vector3 = paper + Vector3(-0.68, random.randf_range(-0.35, 0.35), 0.003)
		var to: Vector3 = paper + Vector3(0.22, random.randf_range(-0.35, 0.35), 0.003)
		bar(from, to, Vector2(0.001, 0.008), Color(0.7, 0.12, 0.1) if path == 0 else Color(0.2, 0.35, 0.6))
	for line: int in 13:
		panel(
			Vector2(0.38 if line % 5 != 4 else 0.22, 0.012), paper + Vector3(0.5, 0.36 - line * 0.055, 0.002),
			Vector3.BACK, Color(0.25, 0.25, 0.24)
		)
	if look % 2 == 0:
		gable_roof(
			Vector3(0.0, 2.02, 0.0), Vector3(1.08, 0.22, 0.32), WOOD * 0.7, BuildingStyle.Layer.WOOD
		)
	else:
		timber(Vector3(0.0, 2.06, 0.02), Vector3(1.02, 0.02, 0.14), 0.7)


## Pfosten mit pfeilförmigen Wanderschildern.
func _add_guide_post(look: int) -> void:
	timber(Vector3(0.0, 1.05, 0.0), Vector3(0.05, 1.3, 0.05), 0.9)
	var height: float = 2.2
	for number: int in 2 + look % 3:
		var turn: float = random.randf() * TAU
		var size: Vector2 = Vector2(random.randf_range(0.42, 0.58), 0.075)
		var color: Color = WHITE if random.randf() < 0.6 else Color(0.85, 0.68, 0.12)
		at = Transform3D(Basis(Vector3.UP, turn), Vector3(0.0, height, 0.0))
		for side: float in [-1.0, 1.0] as Array[float]:
			var shape: PackedVector2Array = []
			for corner: Vector2 in [
				Vector2(0.0, -size.y), Vector2(0.0, size.y), Vector2(size.x, size.y),
				Vector2(size.x + 0.09, 0.0), Vector2(size.x, -size.y)
			] as Array[Vector2]:
				shape.append(Vector2(corner.x * side, corner.y))
			plate(shape, Vector3(0.0, 0.0, 0.058 * side), Vector3(0.0, 0.0, side), color)
			for line: int in 2:
				panel(
					Vector2(size.x * 0.66, 0.018), Vector3(size.x * 0.46, 0.028 - line * 0.05, 0.061 * side),
					Vector3(0.0, 0.0, side), Color(0.15, 0.15, 0.15)
				)
		height -= 0.19


func _add_picnic_table() -> void:
	for plank: int in 5:
		timber(Vector3(0.0, 0.75, (plank - 2) * 0.15), Vector3(0.95, 0.022, 0.068), random.randf_range(0.9, 1.05))
	for side: float in [-1.0, 1.0] as Array[float]:
		for plank: int in 2:
			timber(Vector3(0.0, 0.45, side * (0.62 + plank * 0.14)), Vector3(0.95, 0.022, 0.062))
		beam(Vector3(side * 0.68, 0.43, -0.78), Vector3(side * 0.68, 0.43, 0.78), Vector2(0.03, 0.045), WOOD * 0.85)
		beam(Vector3(side * 0.68, 0.71, -0.36), Vector3(side * 0.68, 0.71, 0.36), Vector2(0.03, 0.04), WOOD * 0.85)
		for leg: float in [-1.0, 1.0] as Array[float]:
			beam(
				Vector3(side * 0.68, 0.0, leg * 0.62), Vector3(side * 0.68, 0.72, leg * 0.24),
				Vector2(0.03, 0.045), WOOD * 0.85
			)


## Wegkreuz aus einem Stück Stein, wie sie in der Eifel an Feldwegen stehen.
func _add_cross(stone: Color) -> void:
	const LAYER: BuildingStyle.Layer = BuildingStyle.Layer.CONCRETE
	block(Vector3(0.0, 0.0, 0.0), Vector3(0.42, 0.12, 0.34), stone * 0.9, LAYER)
	block(Vector3(0.0, 0.42, 0.0), Vector3(0.28, 0.32, 0.2), stone, LAYER)
	block(Vector3(0.0, 0.76, 0.0), Vector3(0.32, 0.035, 0.235), stone * 1.05, LAYER)
	block(Vector3(0.0, 1.42, 0.0), Vector3(0.1, 0.64, 0.075), stone, LAYER)
	block(Vector3(0.0, 1.66, 0.0), Vector3(0.33, 0.1, 0.075), stone, LAYER)
	block(Vector3(0.0, 0.45, 0.205), Vector3(0.19, 0.2, 0.012), stone * 0.75, LAYER)
	cone(Vector3(0.22, 0.12, 0.27), 0.12, 0.06, 0.08, Color(0.5, 0.26, 0.17), 8)
	dome(Vector3(0.22, 0.23, 0.27), Vector3(0.1, 0.12, 0.1), Color(0.55, 0.1, 0.14))


## Heiligenhäuschen mit Nische, Figur und Schieferdach.
func _add_shrine(look: int) -> void:
	var walls: Color = [Color(0.86, 0.83, 0.76), _TUFF, Color(0.9, 0.89, 0.86), Color(0.95, 0.95, 0.95)][look]
	var layer: BuildingStyle.Layer = BuildingStyle.Layer.STONE if look == 3 else BuildingStyle.Layer.PLASTER
	block(Vector3(0.0, 0.05, 0.0), Vector3(0.72, 0.2, 0.55), _BASALT, BuildingStyle.Layer.CONCRETE)
	block(Vector3(0.0, 0.6, 0.0), Vector3(0.6, 0.36, 0.42), walls, layer)
	for side: float in [-1.0, 1.0] as Array[float]:
		block(Vector3(side * 0.47, 1.4, 0.0), Vector3(0.13, 0.44, 0.42), walls, layer)
	block(Vector3(0.0, 1.4, -0.3), Vector3(0.34, 0.44, 0.12), Color(0.35, 0.45, 0.58), BuildingStyle.Layer.PLASTER)
	block(Vector3(0.0, 1.9, 0.0), Vector3(0.6, 0.07, 0.42), walls, layer)
	block(Vector3(0.0, 0.98, 0.02), Vector3(0.36, 0.025, 0.42), _BASALT, BuildingStyle.Layer.CONCRETE)
	# Dreiecke der Giebel, darüber das Dach.
	at = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	gable_roof(Vector3(0.0, 1.95, 0.0), Vector3(0.54, 0.52, 0.74), Color(0.95, 0.95, 0.95), BuildingStyle.Layer.SLATE)
	at = Transform3D.IDENTITY
	for side: float in [-1.0, 1.0] as Array[float]:
		plate(
			[Vector2(-0.6, 0.0), Vector2(0.0, 0.44), Vector2(0.6, 0.0)], Vector3(0.0, 1.96, side * 0.42),
			Vector3(0.0, 0.0, side), walls * 0.92
		)
	cone(Vector3(0.0, 1.0, -0.02), 0.34, 0.1, 0.05, Color(0.3, 0.42, 0.66), 8)
	cone(Vector3(0.0, 1.34, -0.02), 0.1, 0.045, 0.04, Color(0.85, 0.72, 0.6), 8)
	for side: float in [-0.2, 0.2] as Array[float]:
		cone(Vector3(side, 1.0, 0.16), 0.09, 0.035, 0.045, Color(0.8, 0.8, 0.78), 7)
		dome(Vector3(side, 1.08, 0.16), Vector3(0.07, 0.09, 0.07), Color(0.75, 0.3, 0.35), 6)


## Hochsitz: geschlossene Kanzel auf vier Stangen, Leiter hinten.
func _add_hide() -> void:
	const FLOOR: float = 2.9
	for x: float in [-1.0, 1.0] as Array[float]:
		for z: float in [-1.0, 1.0] as Array[float]:
			beam(Vector3(x * 1.0, -0.2, z * 1.0), Vector3(x * 0.68, FLOOR, z * 0.68), Vector2(0.06, 0.06), WOOD * 0.8)
		beam(Vector3(x * 0.95, 0.5, -0.95), Vector3(x * 0.72, 2.5, 0.72), Vector2(0.03, 0.045), WOOD * 0.75)
		beam(Vector3(-x * 0.95, 0.5, x * 0.95), Vector3(x * 0.72, 2.5, x * 0.72), Vector2(0.03, 0.045), WOOD * 0.75)
	timber(Vector3(0.0, FLOOR, 0.0), Vector3(0.78, 0.04, 0.78), 0.85)
	for side: int in 4:
		at = Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(0.0, FLOOR, 0.0))
		timber(Vector3(0.0, 0.5, 0.74), Vector3(0.76, 0.48, 0.018), 0.9)
		timber(Vector3(0.0, 1.62, 0.74), Vector3(0.76, 0.17, 0.018), 0.9)
		timber(Vector3(-0.71, 1.0, 0.74), Vector3(0.05, 0.5, 0.02), 0.8)
	at = Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.0, FLOOR + 1.88, 0.0))
	timber(Vector3.ZERO, Vector3(0.95, 0.025, 1.0), 0.6)
	at = Transform3D.IDENTITY
	for side: float in [-0.24, 0.24] as Array[float]:
		beam(Vector3(side, -0.1, -1.75), Vector3(side, FLOOR + 0.5, -0.8), Vector2(0.035, 0.035), WOOD * 0.8)
	for rung: int in 9:
		var share: float = (rung + 0.7) / 10.0
		var place: Vector3 = Vector3(0.0, lerpf(-0.1, FLOOR + 0.5, share), lerpf(-1.75, -0.8, share))
		timber(place, Vector3(0.24, 0.022, 0.022), 0.9)


func _add_memorial(stone: Color) -> void:
	const LAYER: BuildingStyle.Layer = BuildingStyle.Layer.CONCRETE
	block(Vector3(0.0, 0.02, 0.0), Vector3(1.1, 0.12, 0.75), stone * 0.9, LAYER)
	block(Vector3(0.0, 0.24, 0.0), Vector3(0.85, 0.11, 0.52), stone, LAYER)
	block(Vector3(0.0, 1.35, 0.0), Vector3(0.6, 1.0, 0.24), stone * 1.04, LAYER)
	block(Vector3(0.0, 2.4, 0.0), Vector3(0.68, 0.07, 0.31), stone * 0.95, LAYER)
	panel(Vector2(0.78, 0.95), Vector3(0.0, 1.45, 0.243), Vector3.BACK, Color(0.16, 0.14, 0.12))
	for line: int in 9:
		panel(
			Vector2(random.randf_range(0.35, 0.62), 0.022), Vector3(0.0, 1.82 - line * 0.088, 0.246),
			Vector3.BACK, Color(0.62, 0.52, 0.3)
		)
	for side: float in [-0.6, 0.6] as Array[float]:
		dome(Vector3(side, 0.13, 0.62), Vector3(0.26, 0.22, 0.13), Color(0.18, 0.28, 0.12))
		dome(Vector3(side, 0.24, 0.63), Vector3(0.17, 0.14, 0.1), Color(0.62, 0.1, 0.13))


func _add_vending(look: int) -> void:
	var color: Color = Color(0.13, 0.36, 0.2) if look % 2 == 0 else Color(0.6, 0.12, 0.1)
	tube(Vector3(0.0, -0.2, 0.0), Vector3(0.0, 1.5, 0.0), 0.028, STEEL, 8)
	box(Vector3(0.0, 1.2, 0.07), Vector3(0.14, 0.23, 0.06), color)
	panel(Vector2(0.18, 0.16), Vector3(0.0, 1.28, 0.133), Vector3.BACK, WHITE)
	panel(Vector2(0.12, 0.03), Vector3(0.0, 1.07, 0.133), Vector3.BACK, DARK)
	box(Vector3(0.0, 0.62, 0.12), Vector3(0.15, 0.26, 0.1), color * 0.9)


func _add_fountain(stone: Color) -> void:
	const SIDES: int = 8
	for side: int in SIDES:
		at = Transform3D(Basis(Vector3.UP, TAU * side / SIDES), Vector3.ZERO)
		block(Vector3(0.0, 0.28, 1.3), Vector3(0.58, 0.34, 0.1), stone, BuildingStyle.Layer.CONCRETE)
		block(Vector3(0.0, 0.64, 1.3), Vector3(0.62, 0.035, 0.14), stone * 1.08, BuildingStyle.Layer.CONCRETE)
	at = Transform3D.IDENTITY
	disc(Vector3(0.0, 0.5, 0.0), 1.3, Vector3.UP, Color(0.16, 0.24, 0.25), 16)
	block(Vector3(0.0, 0.8, 0.0), Vector3(0.2, 0.75, 0.2), stone, BuildingStyle.Layer.CONCRETE)
	block(Vector3(0.0, 1.6, 0.0), Vector3(0.27, 0.06, 0.27), stone * 1.05, BuildingStyle.Layer.CONCRETE)
	cone(Vector3(0.0, 1.66, 0.0), 0.3, 0.2, 0.02, stone * 0.95, 8)
	for side: float in [-1.0, 1.0] as Array[float]:
		tube(Vector3(side * 0.2, 1.1, 0.0), Vector3(side * 0.42, 1.06, 0.0), 0.022, STEEL)


func _add_charger() -> void:
	block(Vector3(0.0, 0.02, 0.0), Vector3(0.34, 0.08, 0.26), Color(0.6, 0.6, 0.58), BuildingStyle.Layer.CONCRETE)
	box(Vector3(0.0, 0.92, 0.0), Vector3(0.21, 0.84, 0.13), WHITE)
	box(Vector3(0.0, 1.8, 0.0), Vector3(0.215, 0.05, 0.135), Color(0.1, 0.42, 0.3))
	panel(Vector2(0.22, 0.16), Vector3(0.0, 1.45, 0.133), Vector3.BACK, Color(0.05, 0.08, 0.1))
	for side: float in [-1.0, 1.0] as Array[float]:
		box(Vector3(side * 0.225, 1.1, 0.02), Vector3(0.03, 0.09, 0.05), DARK)
		tube(Vector3(side * 0.24, 1.05, 0.03), Vector3(side * 0.27, 0.35, 0.09), 0.014, DARK)
		tube(Vector3(side * 0.27, 0.35, 0.09), Vector3(side * 0.22, 0.75, 0.05), 0.014, DARK)


## Notrufsäule.
func _add_phone() -> void:
	const ORANGE: Color = Color(0.88, 0.32, 0.04)
	box(Vector3(0.0, 0.75, 0.0), Vector3(0.11, 0.9, 0.09), ORANGE)
	box(Vector3(0.0, 1.66, 0.0), Vector3(0.13, 0.03, 0.11), ORANGE * 0.85)
	panel(Vector2(0.16, 0.3), Vector3(0.0, 1.3, 0.093), Vector3.BACK, Color(0.75, 0.75, 0.74))
	disc(Vector3(0.0, 1.24, 0.096), 0.03, Vector3.BACK, Color(0.7, 0.05, 0.04), 10)


## Zapfsäule auf ihrer Insel.
func _add_pump(look: int) -> void:
	const BRANDS: Array[Color] = [
		Color(0.1, 0.28, 0.55), Color(0.62, 0.1, 0.1), Color(0.1, 0.4, 0.25), Color(0.75, 0.42, 0.05)
	]
	block(Vector3(0.0, 0.0, 0.0), Vector3(0.95, 0.13, 0.55), Color(0.62, 0.62, 0.6), BuildingStyle.Layer.CONCRETE)
	box(Vector3(0.0, 0.95, 0.0), Vector3(0.48, 0.82, 0.24), WHITE)
	box(Vector3(0.0, 1.9, 0.0), Vector3(0.52, 0.14, 0.27), BRANDS[look])
	for front: float in [-1.0, 1.0] as Array[float]:
		var out: Vector3 = Vector3(0.0, 0.0, front)
		panel(Vector2(0.62, 0.42), Vector3(0.0, 1.45, front * 0.243), out, DARK)
		for row: int in 3:
			panel(Vector2(0.34, 0.075), Vector3(0.0, 1.57 - row * 0.12, front * 0.246), out, Color(0.62, 0.68, 0.6))
		panel(Vector2(0.8, 0.3), Vector3(0.0, 0.5, front * 0.243), out, BRANDS[look] * 0.9)
		for nozzle: int in 3:
			var x: float = (nozzle - 1) * 0.24
			var grip: Color = [Color(0.1, 0.35, 0.16), DARK, Color(0.12, 0.2, 0.5)][nozzle]
			box(Vector3(x, 0.98, front * 0.28), Vector3(0.045, 0.1, 0.045), grip)
			tube(Vector3(x, 0.9, front * 0.3), Vector3(x + 0.05, 0.35, front * 0.38), 0.016, DARK)
			tube(Vector3(x + 0.05, 0.35, front * 0.38), Vector3(x + 0.1, 0.8, front * 0.27), 0.016, DARK)


func _add_silo() -> void:
	const RADIUS: float = 1.7
	var sheet: Color = Color(0.66, 0.68, 0.68)
	for leg: int in 6:
		var out: Vector2 = Vector2.from_angle(TAU * leg / 6.0) * RADIUS * 0.92
		tube(Vector3(out.x, -0.2, out.y), Vector3(out.x, 1.9, out.y), 0.07, STEEL)
	cone(Vector3(0.0, 0.7, 0.0), 1.1, 0.25, RADIUS, sheet * 0.9, 18, false)
	cone(Vector3(0.0, 1.8, 0.0), 6.2, RADIUS, RADIUS, sheet, 18, false)
	for ring: int in 6:
		tube(Vector3(0.0, 1.8 + ring * 1.2, 0.0), Vector3(0.0, 1.84 + ring * 1.2, 0.0), RADIUS + 0.025, sheet * 0.85, 18)
	cone(Vector3(0.0, 8.0, 0.0), 0.8, RADIUS + 0.04, 0.22, sheet * 0.95, 18)
	for side: float in [-0.22, 0.22] as Array[float]:
		tube(Vector3(side, 0.4, RADIUS + 0.18), Vector3(side, 8.3, RADIUS + 0.18), 0.02, STEEL)
	for rung: int in 26:
		tube(
			Vector3(-0.22, 0.6 + rung * 0.3, RADIUS + 0.18), Vector3(0.22, 0.6 + rung * 0.3, RADIUS + 0.18),
			0.012, STEEL, 4
		)
