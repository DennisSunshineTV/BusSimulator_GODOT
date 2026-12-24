class_name ReliefMesher
extends RefCounted
## Aufgesetzte Formteile auf der Außenhaut: Stoßfänger, Blenden, Leuchten, Leisten.
##
## An Front und Heck zählt [code]d[/code] in Metern von der Wagenmitte nach außen zur gewählten
## Seite, an den Seitenwänden ist es die Station.

const _EDGE_STEPS: int = 4

var _panel: BodyPanel
var _turn: float = 1.0


## [param side] ist -1 (links), 1 (rechts) oder 0 für Teile über die ganze Breite.
func _init(panel: BodyPanel, side: float = 0.0) -> void:
	_panel = panel
	if panel.face == BodyPanel.Face.FRONT:
		_turn = 1.0 if side < 0.0 else -1.0
	elif panel.face == BodyPanel.Face.REAR:
		_turn = -1.0 if side < 0.0 else 1.0


## Lage auf der Fläche zum Abstand [param d].
func u(d: float) -> float:
	if _panel.face < BodyPanel.Face.FRONT:
		return _panel.at_station(d)
	return _panel.length * 0.5 + _turn * d


func point(d: float, y: float, lift: float = 0.0) -> Vector3:
	return _panel.point(u(d), y, lift)


func frame(d: float, y: float, lift: float = 0.0) -> Transform3D:
	return _panel.frame(u(d), y, lift)


## Kissen zwischen zwei Kurven über [code]d[/code]; der Rand läuft gerundet auf die Haut aus.
func pad(
	target: SurfaceBuilder, from: float, to: float, low: PackedVector2Array,
	high: PackedVector2Array, height: float, radius: float, color: Color
) -> void:
	var near: float = minf(u(from), u(to))
	var far: float = maxf(u(from), u(to))
	var is_turned: bool = u(from) > u(to)
	var spacing: float = 0.05 if _panel.face >= BodyPanel.Face.FRONT else 0.6
	var across: PackedVector2Array = _stations(far - near, radius, ceili((far - near) / spacing))
	var upward: PackedVector2Array = _stations(1.0, 0.0, 1)
	var first: int = target.vertices.size()
	var width: int = across.size()
	var places: PackedVector3Array = []
	var spots: PackedVector2Array = []
	var rows: int = 0
	for column: Vector2 in across:
		var share: float = column.x / (far - near)
		var d: float = lerpf(from, to, 1.0 - share if is_turned else share)
		var bottom: float = SurfaceKit.curve_at(low, d)
		var top: float = SurfaceKit.curve_at(high, d)
		upward = _stations(top - bottom, radius, maxi(1, ceili((top - bottom) / 0.12)), 3)
		rows = upward.size()
		for row: Vector2 in upward:
			places.append(_panel.point(near + column.x, bottom + row.x, column.y * row.y * height - 0.001))
			spots.append(Vector2(_panel.station_of(near + column.x), bottom + row.x))
	# Die Punkte liegen spaltenweise; für die Normalen zählen die Nachbarn beider Richtungen.
	for index: int in places.size():
		var column: int = floori(index / float(rows))
		var row: int = index % rows
		var along: Vector3 = (
			places[mini(column + 1, width - 1) * rows + row] - places[maxi(column - 1, 0) * rows + row]
		)
		var rise: Vector3 = places[column * rows + mini(row + 1, rows - 1)] - places[column * rows + maxi(row - 1, 0)]
		var normal: Vector3 = along.cross(rise)
		if normal.length_squared() < 0.0000000001:
			normal = _panel.normal_at(near + across[column].x, spots[index].y)
		target.add_vertex(places[index], normal.normalized(), spots[index], color)
	for column: int in width - 1:
		for row: int in rows - 1:
			var at: int = first + column * rows + row
			var beside: int = at + rows
			target.add_triangle(at + 1, beside + 1, beside)
			target.add_triangle(at + 1, beside, at)


## Rechteckiges Kissen.
func plate(
	target: SurfaceBuilder, area: Rect2, height: float, radius: float, color: Color
) -> void:
	pad(
		target, area.position.x, area.end.x, [Vector2(0.0, area.position.y)],
		[Vector2(0.0, area.end.y)], height, radius, color
	)


## Stützstellen einer Länge: x ist der Abstand vom Rand, y die Anhebung von 0 bis 1.
## [param rows_at_least] hält die Zahl der Zeilen über alle Spalten gleich.
func _stations(
	length: float, radius: float, count: int, rows_at_least: int = 0
) -> PackedVector2Array:
	var result: PackedVector2Array = []
	var r: float = minf(radius, length * 0.5)
	for step: int in _EDGE_STEPS + 1:
		var angle: float = PI * 0.5 * step / _EDGE_STEPS
		result.append(Vector2(r * (1.0 - cos(angle)), sin(angle)))
	var inner: int = rows_at_least if rows_at_least > 0 else count
	for step: int in range(1, inner):
		result.append(Vector2(lerpf(r, length - r, step / float(inner)), 1.0))
	for step: int in range(_EDGE_STEPS, -1, -1):
		var angle: float = PI * 0.5 * step / _EDGE_STEPS
		result.append(Vector2(length - r * (1.0 - cos(angle)), sin(angle)))
	return result


## Runde Leiste entlang eines Linienzugs aus (d, y), etwa Lichtleiter und Zierstäbe.
func strip(
	target: SurfaceBuilder, path: PackedVector2Array, radius: float, lift: float, color: Color,
	corner: float = 0.03
) -> void:
	const SPACING: float = 0.05
	var fine: PackedVector3Array = []
	var bent: PackedVector3Array = []
	for spot: Vector2 in path:
		bent.append(Vector3(spot.x, spot.y, 0.0))
	if bent.size() > 2:
		bent = ShapeKit.rounded_path(bent, corner, 4)
	for index: int in bent.size() - 1:
		var parts: int = maxi(1, ceili(bent[index].distance_to(bent[index + 1]) / SPACING))
		for part: int in parts:
			var spot: Vector3 = bent[index].lerp(bent[index + 1], part / float(parts))
			fine.append(point(spot.x, spot.y, lift))
	fine.append(point(bent[-1].x, bent[-1].y, lift))
	ShapeKit.pipe(target, fine, radius, 8, color)


## Drehkörper senkrecht auf der Haut; [param profile] wie bei [method ShapeKit.lathe].
func lathe(
	target: SurfaceBuilder, d: float, y: float, lift: float, profile: PackedVector2Array,
	segments: int, color: Color
) -> void:
	var place: Transform3D = frame(d, y, lift)
	ShapeKit.lathe(
		target, place * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), profile, segments, color
	)
