class_name StopMesher
extends RefCounted
## Ausstattung einer Haltestelle: Mast, Wartehalle oder Bank, Papierkorb und Zickzacklinie.

const _HEIGHT: float = 2.45
const _FRAME: Color = Color(0.17, 0.19, 0.21)
const _SHEET: Color = Color(0.84, 0.84, 0.81)
const _INK: Color = Color(0.2, 0.22, 0.25)
const _TIMBER: Color = Color(0.46, 0.33, 0.2)
const _SLAB: Color = Color(0.4, 0.4, 0.38)
const _FASCIA: Color = Color(0.1, 0.3, 0.2)

var _site: PropLayer.Site
var _platform: StopPlatform
var _world: WorldData
## Ursprung und Achsen des gerade gebauten Teils: vorwärts, aufwärts, von der Straße weg.
var _frame: Transform3D


func _init(site: PropLayer.Site, platform: StopPlatform, world: WorldData) -> void:
	_site = site
	_platform = platform
	_world = world


func build() -> void:
	var stop: BusStop = _platform.stop
	var rear: float = _platform.width
	_site.signs.add_bus_stop(
		_platform.place_at(0.0, _platform.mast_offset()), -_platform.outward_at(0.0), stop.name,
		"  ".join(stop.lines)
	)
	if _platform.has_shelter:
		_set_frame(-StopPlatform.SHELTER_BEHIND, rear)
		_add_shelter()
		_set_frame(-StopPlatform.SHELTER_BEHIND + StopPlatform.SHELTER_LENGTH * 0.5 + 0.45, rear)
	else:
		if stop.bench or stop.shelter:
			_set_frame(-2.6, rear - 0.5)
			_add_bench(0.85)
		_set_frame(-1.0, rear - 0.25)
	_add_bin()
	_add_marking()
	if _platform.is_widened:
		_add_railing()


## Geländer hinter dem Bussteig, wo die Böschung abfällt.
func _add_railing() -> void:
	const FIELD: float = 1.5
	const DEEPEST: float = 0.9
	const HEIGHTS: Array[float] = [0.52, 1.02]
	var ends: Array[float] = [
		(_platform.from - _platform.distance) * _platform.side, (_platform.to - _platform.distance) * _platform.side
	]
	var along: float = ends.min()
	var last: Vector3 = Vector3.INF
	while along <= ends.max():
		var foot: Vector3 = _platform.place_at(along, _platform.width - 0.07)
		var below: Vector3 = _platform.place_at(along, _platform.width + 2.2)
		var is_open: bool = foot.y - _world.height_at(Vector2(below.x, below.z)) < DEEPEST
		if _platform.has_shelter and absf(along + StopPlatform.SHELTER_BEHIND) < StopPlatform.SHELTER_LENGTH * 0.5 + 1.0:
			is_open = true
		foot -= _site.origin
		if is_open:
			last = Vector3.INF
		else:
			_site.metal.add_tube(foot + Vector3.DOWN * 0.3, foot + Vector3.UP * HEIGHTS[1], 0.025, 0.025, 6)
			if last.is_finite():
				for height: float in HEIGHTS:
					_site.metal.add_tube(last + Vector3.UP * height, foot + Vector3.UP * height, 0.021, 0.021, 6)
			last = foot
		along += FIELD


func _set_frame(along: float, beyond: float) -> void:
	_frame = Transform3D(
		Basis(_platform.ahead_at(along), Vector3.UP, _platform.outward_at(along)),
		_platform.place_at(along, beyond) - _site.origin
	)


func _box(target: SurfaceBuilder, center: Vector3, half: Vector3, color: Color) -> void:
	target.add_box(_frame * center, _frame.basis * Basis.from_scale(half), color)


## Verglaste Halle mit Stahlrahmen; vorn offen, am vorderen Ende ein Schaukasten.
func _add_shelter() -> void:
	var half: float = StopPlatform.SHELTER_LENGTH * 0.5
	var rear: float = StopPlatform.SHELTER_DEPTH - 0.1
	_box(
		_site.stone, Vector3(0.0, -0.28, StopPlatform.SHELTER_DEPTH * 0.5),
		Vector3(half + 0.15, 0.3, StopPlatform.SHELTER_DEPTH * 0.5), _SLAB
	)
	_site.finish_stone(BuildingStyle.Layer.CONCRETE)
	for bay: int in 4:
		var x: float = lerpf(-half, half, bay / 3.0)
		_add_post(x, rear)
		if bay in [0, 3]:
			_add_post(x, 0.16)
	for height: float in [0.14, 2.14] as Array[float]:
		_box(_site.paint, Vector3(0.0, height, rear), Vector3(half, 0.024, 0.02), _FRAME)
		_box(
			_site.paint, Vector3(-half, height, (rear + 0.16) * 0.5), Vector3(0.02, 0.024, (rear - 0.16) * 0.5),
			_FRAME
		)
	for bay: int in 3:
		var middle: float = lerpf(-half, half, (bay + 0.5) / 3.0)
		_add_pane(Vector3(middle, 1.14, rear), Vector3(half / 3.0 - 0.05, 0.97, 0.005))
	_add_pane(Vector3(-half, 1.14, (rear + 0.16) * 0.5), Vector3(0.005, 0.97, (rear - 0.16) * 0.5 - 0.05))
	_add_showcase(half, (rear + 0.16) * 0.5)
	_add_roof(half)
	_frame.origin += _frame.basis.z * (rear - 0.42)
	_add_bench(1.35)


func _add_post(x: float, z: float) -> void:
	_box(_site.paint, Vector3(x, _HEIGHT * 0.5, z), Vector3(0.035, _HEIGHT * 0.5, 0.035), _FRAME)


## Glasscheibe mit zwei Reihen heller Punkte, damit niemand dagegen läuft.
func _add_pane(center: Vector3, half: Vector3) -> void:
	const SPACING: float = 0.13
	const DOT: float = 0.022
	_box(_site.glass, center, half, Color.WHITE)
	var is_side: bool = half.x < half.z
	var reach: float = maxf(half.x, half.z) - 0.08
	var count: int = floori(reach * 2.0 / SPACING)
	for row: float in [-0.35, 0.3] as Array[float]:
		for dot: int in count + 1:
			var along: float = (dot - count * 0.5) * SPACING
			_box(
				_site.paint, center + Vector3(0.0 if is_side else along, row, along if is_side else 0.0),
				Vector3(0.006 if is_side else DOT, DOT, DOT if is_side else 0.006), _SHEET
			)


## Innen Fahrpläne und Liniennetz, außen ein Plakat.
func _add_showcase(x: float, z: float) -> void:
	const HALF: Vector2 = Vector2(0.52, 0.86)
	const POSTERS: Array[Color] = [
		Color(0.62, 0.2, 0.16), Color(0.16, 0.36, 0.52), Color(0.74, 0.55, 0.16), Color(0.24, 0.42, 0.24)
	]
	var center: Vector3 = Vector3(x, 1.22, z)
	_box(_site.paint, center, Vector3(0.055, HALF.y + 0.06, HALF.x + 0.05), _FRAME)
	_box(_site.paint, center, Vector3(0.058, HALF.y, HALF.x), _SHEET)
	for sheet: int in 2:
		var at: Vector3 = center + Vector3(-0.06, 0.42, -0.25 + sheet * 0.5)
		_box(_site.paint, at + Vector3.UP * 0.29, Vector3(0.002, 0.03, 0.2), _FASCIA)
		for row: int in 9:
			_box(_site.paint, at + Vector3.UP * (0.2 - row * 0.055), Vector3(0.002, 0.009, 0.19), _INK)
	# Liniennetz als Bündel farbiger Striche.
	for line: int in 4:
		var place: Vector3 = center + Vector3(-0.06, -0.34 - line * 0.11, 0.06 * (line - 1.5))
		_box(_site.paint, place, Vector3(0.002, 0.012, 0.34), POSTERS[line])
	var look: int = absi(hash(_platform.stop.osm_id)) % POSTERS.size()
	var poster: Vector3 = center + Vector3(0.06, 0.0, 0.0)
	_box(_site.paint, poster, Vector3(0.002, HALF.y - 0.03, HALF.x - 0.03), POSTERS[look])
	_box(
		_site.paint, poster + Vector3(0.002, 0.22, 0.0), Vector3(0.002, 0.24, 0.36),
		POSTERS[look].lerp(_SHEET, 0.75)
	)
	for row: int in 3:
		_box(
			_site.paint, poster + Vector3(0.002, -0.3 - row * 0.13, 0.05 * row),
			Vector3(0.002, 0.03, 0.34 - 0.05 * row), _SHEET
		)


func _add_roof(half: float) -> void:
	const OVERHANG: float = 0.24
	const THICKNESS: float = 0.05
	var depth: float = StopPlatform.SHELTER_DEPTH * 0.5
	var top: float = _HEIGHT + THICKNESS
	_box(
		_site.paint, Vector3(0.0, top, depth), Vector3(half + OVERHANG, THICKNESS, depth + OVERHANG - 0.04), _FRAME
	)
	var front: Vector3 = Vector3(0.0, top + 0.02, -OVERHANG + 0.02)
	_box(_site.paint, front, Vector3(half + OVERHANG + 0.01, 0.1, 0.025), _FASCIA)
	_box(_site.lens, Vector3(0.0, _HEIGHT - 0.012, depth), Vector3(half * 0.6, 0.012, 0.05), Color.WHITE)
	_site.shelter_lamps.append(_frame * Vector3(0.0, _HEIGHT - 0.05, depth) + _site.origin)
	var normal: Vector3 = -_frame.basis.z
	_site.signs.write(LabelSpec.create(
		_platform.stop.name, _frame * (front + Vector3(0.0, 0.0, -0.03)) + _site.origin,
		Basis(Vector3.UP.cross(normal), Vector3.UP, normal), 0.1, half * 1.8, _SHEET
	))


## Sitzbank aus Holzlatten auf einem Stahlgestell, zur Straße gewandt.
func _add_bench(half: float) -> void:
	for slat: int in 5:
		_box(
			_site.paint, Vector3(0.0, 0.46, -0.17 + slat * 0.085), Vector3(half, 0.016, 0.034), _TIMBER
		)
	for end: float in [-1.0, 1.0] as Array[float]:
		var x: float = end * (half - 0.28)
		_box(_site.paint, Vector3(x, 0.425, 0.0), Vector3(0.022, 0.018, 0.21), _FRAME)
		_box(_site.paint, Vector3(x, 0.2, 0.06), Vector3(0.022, 0.22, 0.03), _FRAME)
		_box(_site.paint, Vector3(x, 0.01, 0.0), Vector3(0.03, 0.008, 0.17), _FRAME)


func _add_bin() -> void:
	const GREEN: Color = Color(0.12, 0.27, 0.18)
	var foot: Vector3 = _frame.origin
	_site.metal.add_tube(foot + Vector3.DOWN * 0.1, foot + Vector3.UP * 1.05, 0.025, 0.025, 6)
	var body: Vector3 = foot - _frame.basis.x * 0.17 + Vector3.UP * 0.48
	_site.paint.add_tube(body, body + Vector3.UP * 0.48, 0.135, 0.155, 12, GREEN)
	_site.paint.add_tube(body + Vector3.UP * 0.4, body + Vector3.UP * 0.401, 0.155, 0.0, 12, Color(0.03, 0.03, 0.03))
	_site.paint.add_tube(body, body + Vector3.DOWN * 0.001, 0.135, 0.0, 12, GREEN)


## Zickzacklinie (Zeichen 299) entlang des erhöhten Bords.
func _add_marking() -> void:
	const TOOTH: float = 1.5
	const LEAST_TEETH: int = 5
	const INNER: float = 1.4
	var segment: RoadSegment = _platform.geometry.segment
	var count: int = floori((_platform.to - _platform.from) / TOOTH)
	if segment.surface != WorldTypes.Surface.ASPHALT or count < LEAST_TEETH:
		return
	# Außerorts schließt sie an die Randlinie an.
	var outer: float = 0.42 if not segment.in_town else 0.24
	for tooth: int in count:
		var is_even: bool = tooth % 2 == 0
		var start: float = _platform.from + tooth * TOOTH
		_site.add_stripe(
			_beside_kerb(start, INNER if is_even else outer),
			_beside_kerb(start + TOOTH, outer if is_even else INNER), 0.12
		)


## Stelle auf der Fahrbahn, [param gap] Meter vom Bordstein entfernt.
func _beside_kerb(distance: float, gap: float) -> Vector3:
	var geometry: RoadGeometry = _platform.geometry
	return geometry.sample(distance, _platform.side * (geometry.half_at(distance) - gap))
