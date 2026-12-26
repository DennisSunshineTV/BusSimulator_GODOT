class_name FencePlanner
extends RefCounted
## Fasst ein Grundstück mit Zäunen, Hecken und Mauern ein. Vor dem Haus ist die Einfriedung
## niedrig, dahinter bietet sie Sichtschutz.


## Lücke im Zaun für Zufahrt oder Weg.
class Gap:
	extends RefCounted
	var center: Vector2
	var half_width: float


## Bauart einer Grenze.
class Style:
	extends RefCounted
	var kind: Plot.Fence
	var height: float
	var look: int


## So viele von hundert Gärten sind ringsum eingezäunt.
const _ENCLOSED_SHARE: int = 86
const _SHORTEST: float = 0.7
const _SHORTEST_HEDGE: float = 2.0
## Zwischen Hauswand und Zaun muss man hindurchgehen können, sonst entfällt der Zaun.
const _FRONT_CLEARANCE: float = 1.1
## Vom Gehweg zurückgesetzt, Hecken brauchen mehr Platz.
const _SETBACK: float = 0.18
const _HEDGE_SETBACK: float = 0.5
const _NO_FENCE: int = -1
## So nah an einer Lücke muss ein Zaun verlaufen, um sie freizulassen.
const _GAP_REACH: float = 1.4

var _site: PlotSite
var _gaps: Array[Gap] = []
var _shop_ways: Array[PackedVector2Array] = []
var _front_kind: int = _NO_FENCE
var _front_height: float = 0.9
## So weit steht der Zaun gerade hinter der Grundstücksgrenze, an der die Zufahrten beginnen.
var _inset: float = 0.0
var _look: int


func _init(site: PlotSite) -> void:
	_site = site


func enclose() -> void:
	for patch: Plot.Patch in _site.plot.patches:
		if patch.is_entry:
			var gap: Gap = Gap.new()
			gap.center = (patch.corners[0] + patch.corners[1]) * 0.5
			gap.half_width = patch.corners[0].distance_to(patch.corners[1]) * 0.5
			_gaps.append(gap)
	_shop_ways = _site.shop_ways()
	_look = _site.random.randi() & 0xFFFF
	_choose_front()
	var garden: Style = _choose_boundary(_site.random)
	for edge: Plot.Edge in _site.plot.sides:
		match edge.limit:
			Plot.Limit.STREET:
				_fence_street(edge)
			Plot.Limit.NEIGHBOUR:
				_fence_neighbour(edge)
			Plot.Limit.OPEN:
				if _is_enclosed(_site.plot.house):
					_fence_boundary(edge, garden, _HEDGE_SETBACK)


static func _is_enclosed(house: BuildingData) -> bool:
	return absi(hash(house.variation)) % 100 < _ENCLOSED_SHARE


func _choose_front() -> void:
	var choice: float = _site.between(0.0, 1.0)
	if _site.front_gap() < PlotDesigner.NARROW_FRONT:
		# Alter Ortskern: Hofmauer in der Baulücke.
		if choice < 0.6:
			_front_kind = Plot.Fence.WALL
			_front_height = _site.between(1.6, 2.1)
		elif choice < 0.75:
			_front_kind = Plot.Fence.BARS
			_front_height = 1.3
		return
	if choice < 0.2:
		_front_kind = Plot.Fence.LOW_WALL
		_front_height = _site.between(0.35, 0.65)
	elif choice < 0.42:
		_front_kind = Plot.Fence.HEDGE
		_front_height = _site.between(0.75, 1.2)
	elif choice < 0.58:
		_front_kind = Plot.Fence.PICKETS
		_front_height = _site.between(0.75, 0.95)
	elif choice < 0.74:
		_front_kind = Plot.Fence.BARS
		_front_height = _site.between(0.85, 1.05)


## Einwärts zeigende Senkrechte einer Kante.
func _into_plot(edge: Plot.Edge) -> Vector2:
	var side: Vector2 = (edge.to - edge.from).orthogonal().normalized()
	var probe: Vector2 = (edge.from + edge.to) * 0.5 + side * 0.05
	return side if _site.plot.contains(probe) else -side


func _fence_street(edge: Plot.Edge) -> void:
	# Vor einem Laden bleibt die Straßenseite offen.
	if _front_kind == _NO_FENCE or not _site.plot.house.trade.is_empty():
		return
	var kind: Plot.Fence = _front_kind as Plot.Fence
	var setback: float = _HEDGE_SETBACK if kind == Plot.Fence.HEDGE else _SETBACK
	const ROUNDING: float = 0.03
	_inset = maxf(setback, _site.road_setback(edge.from, edge.to) + ROUNDING)
	var inset: Vector2 = _into_plot(edge) * _inset
	_add_run(edge.from + inset, edge.to + inset, kind, _front_height, _FRONT_CLEARANCE, _look)
	_inset = 0.0


## Die Grenze zum Nachbarn baut nur einer von beiden.
func _fence_neighbour(edge: Plot.Edge) -> void:
	var house: BuildingData = _site.plot.house
	var is_dwelling: bool = edge.neighbour.kind in WorldTypes.DWELLINGS
	if is_dwelling and PlotBorder.precedes(edge.neighbour, house):
		return
	if not _is_enclosed(house) and not (is_dwelling and _is_enclosed(edge.neighbour)):
		return
	var shared: RandomNumberGenerator = RandomNumberGenerator.new()
	shared.seed = house.variation ^ edge.neighbour.variation
	_fence_boundary(edge, _choose_boundary(shared), 0.0)


static func _choose_boundary(random: RandomNumberGenerator) -> Style:
	var style: Style = Style.new()
	style.look = random.randi() & 0xFFFF
	var choice: float = random.randf()
	if choice < 0.4:
		style.kind = Plot.Fence.HEDGE
		style.height = random.randf_range(1.4, 1.95)
	elif choice < 0.8:
		style.kind = Plot.Fence.MESH
		style.height = random.randf_range(1.0, 1.4)
	elif choice < 0.9:
		style.kind = Plot.Fence.SCREEN
		style.height = 1.8
	else:
		style.kind = Plot.Fence.WALL
		style.height = random.randf_range(1.2, 1.8)
	return style


func _fence_boundary(edge: Plot.Edge, style: Style, setback: float) -> void:
	var kind: Plot.Fence = style.kind
	var height: float = style.height
	var look: int = style.look
	var inset: Vector2 = _into_plot(edge) * setback
	# Neben dem Vorgarten bleibt die Grenze niedrig, damit man die Straße einsehen kann.
	var from: Vector2 = edge.from + inset
	var to: Vector2 = edge.to + inset
	var line: float = _site.house.position.y
	var a: float = _site.plot.to_local(from).y
	var b: float = _site.plot.to_local(to).y
	if minf(a, b) >= line - 0.5 or maxf(a, b) <= line or absf(b - a) < 1.0:
		var is_front: bool = maxf(a, b) <= line
		_add_run(from, to, kind, minf(height, 1.0) if is_front else height, 0.12, look)
		return
	var split: Vector2 = from.lerp(to, clampf((line - a) / (b - a), 0.0, 1.0))
	var front_from: Vector2 = from if a < b else split
	var front_to: Vector2 = split if a < b else to
	if kind in [Plot.Fence.HEDGE, Plot.Fence.MESH]:
		_add_run(front_from, front_to, kind, minf(height, 1.0), 0.12, look)
	_add_run(split if a < b else from, to if a < b else split, kind, height, 0.12, look)


## Setzt einen Zaun auf eine Strecke und spart Gebäude und Zufahrten aus.
func _add_run(
	from: Vector2, to: Vector2, kind: Plot.Fence, height: float, clearance: float, look: int
) -> void:
	for part: PackedVector2Array in _site.open_parts(from, to, clearance):
		var rest: Array[PackedVector2Array] = [PackedVector2Array([part[0], part[-1]])]
		for way: PackedVector2Array in _shop_ways:
			var kept: Array[PackedVector2Array] = []
			for line: PackedVector2Array in rest:
				kept.append_array(Geometry2D.clip_polyline_with_polygon(line, way))
			rest = kept
		for line: PackedVector2Array in rest:
			_add_between_gaps(line[0], line[-1], kind, height, look)


func _add_between_gaps(
	from: Vector2, to: Vector2, kind: Plot.Fence, height: float, look: int
) -> void:
	var length: float = from.distance_to(to)
	if length < _SHORTEST:
		return
	var direction: Vector2 = (to - from) / length
	var spans: Array[Vector2] = [Vector2(0.0, length)]
	for gap: Gap in _gaps:
		var at: float = (gap.center - from).dot(direction)
		if absf((gap.center - from).cross(direction)) > _GAP_REACH + _inset:
			continue
		var near: float = at - gap.half_width - 0.05
		var far: float = at + gap.half_width + 0.05
		var rest: Array[Vector2] = []
		for span: Vector2 in spans:
			if near >= span.y or far <= span.x:
				rest.append(span)
				continue
			if near - span.x > 0.0:
				rest.append(Vector2(span.x, near))
			if span.y - far > 0.0:
				rest.append(Vector2(far, span.y))
			if near > span.x - 0.5 and far < span.y + 0.5:
				_add_gate(from + direction * near, from + direction * far, kind, height, look)
		spans = rest
	for span: Vector2 in spans:
		if span.y - span.x < (_SHORTEST_HEDGE if kind == Plot.Fence.HEDGE else _SHORTEST):
			continue
		var border: Plot.Border = Plot.Border.new()
		border.from = from + direction * span.x
		border.to = from + direction * span.y
		border.kind = kind
		border.height = height
		border.look = look
		border.ends_from = span.x > 0.0
		border.ends_to = span.y < length
		_site.plot.borders.append(border)


## Tor in einer Lücke; breite Zufahrten stehen meist offen.
func _add_gate(from: Vector2, to: Vector2, kind: Plot.Fence, height: float, look: int) -> void:
	if kind in [Plot.Fence.HEDGE, Plot.Fence.LOW_WALL, Plot.Fence.SCREEN]:
		return
	var is_wide: bool = from.distance_to(to) > 2.0
	var is_yard: bool = kind == Plot.Fence.WALL
	if is_wide and (_has_car_behind(from, to) or not _site.chance(0.6 if is_yard else 0.3)):
		return
	if from.distance_to(to) > 6.0 or not is_wide and not _site.chance(0.7):
		return
	var gate: Plot.Gate = Plot.Gate.new()
	gate.from = from
	gate.to = to
	gate.kind = kind
	gate.height = height
	gate.look = look
	_site.plot.gates.append(gate)


## Wo ein Auto dicht hinter der Einfahrt steht, bleibt das Tor offen.
func _has_car_behind(from: Vector2, to: Vector2) -> bool:
	for car: Plot.Car in _site.plot.cars:
		if car.place.distance_to((from + to) * 0.5) < 3.2:
			return true
	return false
