class_name TradeSign
extends RefCounted
## Ladenschild über dem Erdgeschoss und Markisen über den Schaufenstern.

## Tafelfarben, dazu je eine Schriftfarbe.
const _BOARDS: Array[Color] = [
	Color(0.07, 0.17, 0.11), Color(0.3, 0.05, 0.06), Color(0.06, 0.11, 0.24), Color(0.12, 0.12, 0.13),
	Color(0.87, 0.84, 0.74), Color(0.9, 0.9, 0.89), Color(0.82, 0.6, 0.1),
]
const _INKS: Array[Color] = [
	Color(0.92, 0.86, 0.66), Color(0.94, 0.92, 0.86), Color(0.92, 0.93, 0.95), Color(0.9, 0.9, 0.88),
	Color(0.24, 0.12, 0.07), Color(0.62, 0.07, 0.07), Color(0.12, 0.1, 0.08),
]
## Ab dieser Farbe sind Tafeln hell; sie leuchten abends von innen.
const _FIRST_LIGHT: int = 4
const _LETTER_WIDTH: float = 0.72
const _AWNINGS: PackedStringArray = [
	"Bäckerei", "Metzgerei", "Café", "Eiscafé", "Blumen", "Lebensmittel", "Mode", "Schreibwaren"
]


## Baut das Schild eines Gebäudes; [code]null[/code], wenn an der Front kein Platz ist.
static func add(canvas: PartCanvas, model: BuildingModel) -> LabelSpec:
	var front: BuildingModel.Wall = null
	for wall: BuildingModel.Wall in model.walls:
		if wall.is_front:
			front = wall
	if front == null or front.length < 2.6:
		return null
	var look: int = absi(model.building.variation)
	var is_hall: bool = model.style.kind == WorldTypes.BuildingKind.INDUSTRIAL
	var height: float = _hall_height(model, front) if is_hall else 0.46
	var width: float = clampf(
		model.building.sign_text().length() * height * _LETTER_WIDTH * 0.62 + height * 1.4, 1.4,
		front.length - 0.8
	)
	var level: float = _level(model, height, is_hall)
	var middle: float = front.length * 0.5 if is_hall else _beside_porches(model, front, width)
	if model.is_blocked(front, middle, level):
		return null
	var place: Vector2 = front.point(middle, 0.07)
	var center: Vector3 = Vector3(place.x, model.floor_height + level, place.y)
	var right: Vector3 = Vector3(front.direction.x, 0.0, front.direction.y)
	var out: Vector3 = Vector3(front.normal.x, 0.0, front.normal.y)
	var basis: Basis = Basis(right, Vector3.UP, out)
	var kind: int = (look >> 3) % _BOARDS.size()
	canvas.painted_box(
		center, Basis(right * width * 0.5, Vector3.UP * height * 0.5, out * 0.06),
		_BOARDS[kind] if kind < _FIRST_LIGHT else Color(0.5, 0.5, 0.51)
	)
	if kind >= _FIRST_LIGHT:
		var face: Transform3D = Transform3D(basis, center + out * 0.063 - canvas.origin)
		var half: Vector2 = Vector2(width * 0.5 - 0.025, height * 0.5 - 0.025)
		canvas.lens.add_polygon(
			[-half, Vector2(-half.x, half.y), half, Vector2(half.x, -half.y)], face,
			Color(_BOARDS[kind], 0.16)
		)
	else:
		_add_spotlights(canvas, center + Vector3.UP * height * 0.5, right * width, out)
	if model.building.trade in _AWNINGS and (look >> 6) % 5 < 3:
		_add_awnings(canvas, model)
	elif is_hall and model.building.has_shop:
		_add_canopy(canvas, model, _BOARDS[kind])
	return LabelSpec.create(
		model.building.sign_text(), center + out * 0.072, basis, height * 0.5, width - height * 0.5, _INKS[kind]
	)


## An langen Hallen ist das Schild so groß, dass es über den Parkplatz hinweg zu lesen ist.
static func _hall_height(model: BuildingModel, front: BuildingModel.Wall) -> float:
	const LEAST: float = 0.85
	const MOST: float = 2.4
	const SHARE: float = 0.09
	const ABOVE_DOORS: float = 4.2
	return clampf(minf(front.length * SHARE, model.style.eaves - ABOVE_DOORS), LEAST, MOST)


## Vordach in der Farbe des Schilds über allen Schaufenstern einer Halle.
static func _add_canopy(canvas: PartCanvas, model: BuildingModel, color: Color) -> void:
	const DEPTH: float = 1.3
	const LEAST_DEPTH: float = 0.4
	const HEIGHT: float = 0.34
	const BESIDE: float = 0.5
	const ABOVE: float = 0.3
	var panels: Array[BuildingModel.WallPanel] = _shop_panels(model)
	if panels.is_empty():
		return
	var first: Vector3 = panels[0].at(-BESIDE, panels[0].size.y)
	var last: Vector3 = panels[-1].at(panels[-1].size.x + BESIDE, panels[-1].size.y)
	var right: Vector3 = panels[0].right
	var out: Vector3 = right.cross(Vector3.UP)
	var depth: float = DEPTH
	for place: Vector3 in [first, (first + last) * 0.5, last] as Array[Vector3]:
		depth = minf(depth, model.overhang_before(place, out, DEPTH))
	if depth < LEAST_DEPTH:
		return
	var center: Vector3 = (first + last) * 0.5 + out * depth * 0.5
	center.y = maxf(first.y, last.y) + ABOVE + HEIGHT * 0.5
	canvas.painted_box(center, Basis(
		right * (last - first).dot(right) * 0.5, Vector3.UP * HEIGHT * 0.5, out * depth * 0.5
	), color)


## Mitte des Schilds entlang der Wand: möglichst mittig, aber nicht hinter einem Vordach.
static func _beside_porches(model: BuildingModel, front: BuildingModel.Wall, width: float) -> float:
	const PORCH: float = 0.75
	const EDGE: float = 0.3
	var middle: float = front.length * 0.5
	var places: Array[float] = [middle]
	var porches: Array[Vector2] = []
	for panel: BuildingModel.WallPanel in model.panels:
		if panel.wall != front or panel.kind != BuildingModel.Opening.DOOR:
			continue
		var door: Vector3 = panel.at(panel.size.x * 0.5, 0.0)
		var along: float = (Vector2(door.x, door.z) - front.point(0.0)).dot(front.direction)
		var reach: float = (panel.size.x + width) * 0.5 + PORCH
		porches.append(Vector2(along - reach, along + reach))
		places.append_array([along - reach, along + reach])
	places.sort_custom(func(a: float, b: float) -> bool: return absf(a - middle) < absf(b - middle))
	for place: float in places:
		if place - width * 0.5 < EDGE or place + width * 0.5 > front.length - EDGE:
			continue
		if porches.all(func(porch: Vector2) -> bool: return place < porch.x + 0.01 or place > porch.y - 0.01):
			return place
	return middle


## Mitte des Schilds über dem Fußboden: an Häusern über den Schaufenstern, an Hallen unterm Dach.
static func _level(model: BuildingModel, height: float, is_hall: bool) -> float:
	if is_hall:
		return maxf(model.style.eaves - 0.5 - height * 0.5, 2.9)
	var level: float = OpeningPlanner.SHOP_HEAD + 0.12 + height * 0.5
	if model.style.levels == 1:
		return minf(level, model.style.eaves - 0.1 - height * 0.5)
	return level


## Kleine Strahler an Auslegern über dunklen Tafeln.
static func _add_spotlights(canvas: PartCanvas, top: Vector3, span: Vector3, out: Vector3) -> void:
	const STEEL: Color = Color(0.15, 0.15, 0.16)
	var count: int = clampi(roundi(span.length() / 1.3), 2, 5)
	for lamp: int in count:
		var root: Vector3 = top + span * ((lamp + 0.5) / count - 0.5)
		var head: Vector3 = root + out * 0.34 + Vector3.UP * 0.16
		canvas.tube(root, head, 0.01, 4, STEEL)
		canvas.painted_box(head, Basis(span.normalized() * 0.07, Vector3.UP * 0.025, out * 0.045), STEEL)


static func _add_awnings(canvas: PartCanvas, model: BuildingModel) -> void:
	const LEAST_REACH: float = 0.45
	const COLORS: Array[Color] = [
		Color(0.5, 0.1, 0.09), Color(0.12, 0.3, 0.18), Color(0.72, 0.6, 0.4), Color(0.16, 0.22, 0.38)
	]
	var color: Color = COLORS[absi(model.building.variation >> 9) % COLORS.size()]
	# Vor engen Gehwegen sind Markisen nur halb ausgefahren oder fehlen ganz.
	var reach: float = 1.0
	for panel: BuildingModel.WallPanel in _shop_panels(model):
		var middle: Vector3 = panel.at(panel.size.x * 0.5, panel.size.y)
		var depth: float = model.overhang_before(
			middle, panel.right.cross(panel.up), BuildingKit.AWNING_DEPTH
		)
		reach = minf(reach, depth / BuildingKit.AWNING_DEPTH)
	if reach < LEAST_REACH:
		return
	for panel: BuildingModel.WallPanel in _shop_panels(model):
		canvas.place(BuildingKit.Part.AWNING, Transform3D(
			Basis(panel.right * (panel.size.x + 0.16), panel.up, panel.right.cross(panel.up) * reach),
			panel.at(-0.08, panel.size.y + 0.05)
		), color)


static func _shop_panels(model: BuildingModel) -> Array[BuildingModel.WallPanel]:
	return model.panels.filter(func(panel: BuildingModel.WallPanel) -> bool:
		return panel.kind == BuildingModel.Opening.SHOP and panel.wall.is_front
	)
