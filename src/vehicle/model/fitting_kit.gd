class_name FittingKit
extends RefCounted
## Anbauteile, die Front und Heck gemeinsam haben: Kennzeichen, Zielanzeige, Fugen, Lamellen.

const BLACK: Color = Color(0.035, 0.036, 0.04)
const DARK: Color = Color(0.075, 0.077, 0.08)
const GLOSS: Color = Color(0.012, 0.012, 0.014)
const SATIN: Color = Color(0.72, 0.73, 0.74)
const PLATE: Vector2 = Vector2(0.52, 0.112)


## Kennzeichenträger mit Schild; [param y] ist die Unterkante, [param lift] der Abstand zur Haut.
static func add_plate(parts: PartSet, relief: ReliefMesher, y: float, lift: float) -> void:
	var target: SurfaceBuilder = parts.on(PartSet.TRIM)
	var half: float = PLATE.x * 0.5
	relief.plate(target, Rect2(-half - 0.012, y - 0.012, PLATE.x + 0.024, PLATE.y + 0.024), lift + 0.008, 0.01, BLACK)
	relief.plate(target, Rect2(-half, y, PLATE.x, PLATE.y), lift + 0.012, 0.003, Color(0.86, 0.86, 0.84))
	# Blaues Euro-Feld, vom Betrachter aus links.
	var from: float = -half + 0.004 if relief.u(0.1) > relief.u(0.0) else half - 0.044
	relief.plate(target, Rect2(from, y + 0.004, 0.04, PLATE.y - 0.008), lift + 0.0135, 0.002, Color(0.02, 0.1, 0.5))


## Mitte der Beschriftung des Kennzeichens.
static func plate_place(panel: BodyPanel, y: float, lift: float) -> Transform3D:
	return panel.frame(panel.length * 0.5 + 0.02, y + PLATE.y * 0.5, lift + 0.015)


## Leuchtfeld in schwarzem Gehäuse hinter der Scheibe.
static func add_display(parts: PartSet, panel: BodyPanel, area: Rect2, uv: Rect2) -> void:
	var case: Rect2 = area.grow_individual(0.32, 0.03, 0.32, 0.08)
	panel.patch(parts.on(PartSet.TRIM), case, 0.0, -0.045, BLACK)
	panel.patch(parts.on(PartSet.PLASTIC), case, 0.0, -0.09, Color(0.12, 0.12, 0.125), true)
	var target: SurfaceBuilder = parts.on(PartSet.DISPLAY)
	var first: int = target.uvs.size()
	panel.patch(target, area, 0.0, -0.04)
	for at: int in range(first, target.uvs.size()):
		target.uvs[at] = uv.position + target.uvs[at] / area.size * uv.size


## Fuge um eine Klappe.
static func add_seam(parts: PartSet, panel: BodyPanel, area: Rect2, lift: float = 0.0015) -> void:
	const WIDTH: float = 0.007
	var trim: SurfaceBuilder = parts.on(PartSet.TRIM)
	for edge: Rect2 in [
		Rect2(area.position.x, area.position.y, area.size.x, WIDTH),
		Rect2(area.position.x, area.end.y, area.size.x, WIDTH),
		Rect2(area.position.x, area.position.y, WIDTH, area.size.y),
		Rect2(area.end.x, area.position.y, WIDTH, area.size.y + WIDTH),
	] as Array[Rect2]:
		panel.patch(trim, edge, 0.0, lift, BLACK)


## Schwarzes Feld mit waagerechten Lamellen; [param area] in Abstand und Höhe.
static func add_louvres(
	parts: PartSet, relief: ReliefMesher, area: Rect2, lift: float, pitch: float
) -> void:
	var trim: SurfaceBuilder = parts.on(PartSet.TRIM)
	relief.plate(trim, area, lift, 0.008, BLACK)
	var count: int = floori((area.size.y - 0.02) / pitch)
	for slat: int in count:
		var y: float = area.position.y + (slat + 0.5) * area.size.y / count
		relief.plate(
			trim, Rect2(area.position.x + 0.015, y - pitch * 0.28, area.size.x - 0.03, pitch * 0.5),
			lift + 0.012, 0.006, DARK
		)


## Runde LED-Leuchte: Chromring und gewölbte Linse.
static func add_module(
	parts: PartSet, relief: ReliefMesher, glow: StringName, spot: Vector2, radius: float, lift: float
) -> void:
	relief.lathe(
		parts.on(PartSet.CHROME), spot.x, spot.y, lift,
		[
			Vector2(radius, 0.002), Vector2(radius * 1.08, 0.009), Vector2(radius * 1.22, 0.01),
			Vector2(radius * 1.34, -0.002),
		], 28, SATIN
	)
	relief.lathe(
		parts.on(glow), spot.x, spot.y, lift,
		[
			Vector2(0.0, radius * 0.42), Vector2(radius * 0.55, radius * 0.34),
			Vector2(radius * 0.85, radius * 0.16), Vector2(radius, 0.002),
		], 24, Color.WHITE
	)
