class_name HeadwearMesher
extends RefCounted
## Strickmütze und Schirmmütze, aufgebaut auf der Kopfoberfläche.


static func build(skin: SkinBuilder, head: HeadMesher, shape: PersonShape) -> void:
	match shape.headwear:
		PersonShape.Headwear.BEANIE:
			_add_dome(skin, head, shape, 0.058, 0.075, 0.2, SkinBuilder.Matter.KNIT, SkinBuilder.Part.RIB)
		PersonShape.Headwear.CAP:
			_add_dome(skin, head, shape, 0.045, 0.21, 0.0, SkinBuilder.Matter.WOVEN, SkinBuilder.Part.SEAMS)
			_add_visor(skin, head, shape)


## Haube bis zur Höhe [param rim]; mit [param cuff] ist der Rand so hoch umgeschlagen.
static func _add_dome(
	skin: SkinBuilder, head: HeadMesher, shape: PersonShape, thickness: float, rim: float, cuff: float,
	matter: SkinBuilder.Matter, part: SkinBuilder.Part
) -> void:
	const CENTER: Vector3 = Vector3(0.0, 0.1, -0.045)
	const ROWS: int = 16
	var points: PackedVector3Array = []
	var shades: PackedFloat32Array = []
	for row: int in ROWS:
		# Die letzten beiden Zeilen schlagen den Rand nach innen.
		var share: float = minf(row / float(ROWS - 3), 1.0)
		for column: int in HeadForm.COLUMNS:
			var turn: float = HeadForm.azimuth(column)
			var end: float = rim - 0.05 * (1.0 - cos(turn))
			var up: float = lerpf(0.5, end, share)
			var angle: float = lerpf(PI * 0.5, asin(clampf((end - CENTER.y) / 0.42, -0.9, 0.9)), share)
			# Runde Haube mit etwas Luft am Scheitel.
			var radius: Vector3 = Vector3(0.336, 0.42, 0.424)
			var place: Vector3 = CENTER + Vector3(
				sin(turn) * cos(angle) * radius.x, sin(angle) * radius.y, cos(turn) * cos(angle) * radius.z
			)
			var out: Vector3 = Vector3(sin(turn), 0.0, cos(turn))
			var lift: float = thickness * 0.45
			if cuff > 0.0:
				lift += thickness * 0.55 * smoothstep(end + cuff, end + cuff - 0.03, up)
			if row >= ROWS - 2:
				lift -= 0.034 * (row - ROWS + 3)
				place.y += 0.022 * (row - ROWS + 2)
			points.append(head.to_body(place + out * lift))
			shades.append(1.0 if row < ROWS - 1 else 0.4)
	skin.sheet(
		points, HeadForm.COLUMNS, shape.accessory_color, matter, points, float(part), HeadMesher.chain(), [], shades
	)


static func _add_visor(skin: SkinBuilder, head: HeadMesher, shape: PersonShape) -> void:
	const COLUMNS: int = 15
	const HALF: float = 1.05
	var points: PackedVector3Array = []
	for row: int in 6:
		# Oberseite nach vorn, dann die Unterseite zurück.
		var share: float = [0.0, 0.5, 1.0, 1.0, 0.5, 0.0][row]
		for column: int in COLUMNS:
			var turn: float = lerpf(-HALF, HALF, column / float(COLUMNS - 1))
			var arch: float = cos(turn * PI * 0.5 / HALF)
			var reach: float = 0.36 * share * pow(maxf(arch, 0.0), 0.55)
			var place: Vector3 = Vector3(sin(turn) * 0.36, 0.215, cos(turn) * 0.42 - 0.03 + reach)
			place.y -= 0.1 * share * share + 0.09 * (1.0 - arch) + (0.012 if row > 2 else 0.0)
			points.append(head.to_body(place))
	skin.sheet(
		points, COLUMNS, shape.accessory_color, SkinBuilder.Matter.WOVEN, points, float(SkinBuilder.Part.PLAIN), HeadMesher.chain()
	)
