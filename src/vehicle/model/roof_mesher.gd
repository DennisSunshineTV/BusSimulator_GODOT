class_name RoofMesher
extends RefCounted
## Dachaufbauten: windschnittige Hauben über Klimaanlage und Batterien, Dachluken, Antennen.

const _GREY: Color = Color(0.2, 0.205, 0.21)
const _DARK: Color = Color(0.05, 0.052, 0.056)
const _NOSE: float = 0.62
const _TAIL: float = 0.2
const _GUTTER_X: float = 0.93

var _plan: BodyPlan
var _target: SurfaceBuilder
var _height: float
var _color: Color


static func build(plan: BodyPlan, parts: PartSet) -> void:
	var mesher: RoofMesher = RoofMesher.new()
	mesher._plan = plan
	mesher._target = parts.on(PartSet.TRIM)
	mesher._height = plan.spec.height - plan.shape.roof
	mesher._color = plan.spec.paint.darkened(0.06)
	mesher._build()


func _build() -> void:
	var from: float = _plan.segment.front + (1.25 if _plan.is_first() else 0.45)
	var to: float = _plan.segment.back - (0.8 if _plan.is_last() else 0.45)
	var middle: float = (from + to) * 0.5
	_add_gutters(from - 0.25, to + 0.25)
	if _plan.is_first():
		_add_antennas(from - 0.35)
	if _plan.spec.id == BusSpec.Id.COACH:
		_add_shell(Vector2(middle - 1.9, middle + 1.6), 1.72)
		_add_fans(middle - 0.05, 3)
		_add_hatch(middle - 3.3)
		_add_hatch(middle + 3.1)
	elif _plan.spec.drive == BusSpec.Drive.ELECTRIC:
		# Eine durchgehende Haube über Batterien und Klimaanlage.
		var span: Vector2 = Vector2(from, to)
		_add_shell(span, 1.78)
		_add_fans(from + 1.75, 2)
		var modules: int = maxi(1, roundi((to - from - 2.8) / 1.25))
		for module: int in modules + 1:
			_add_joint(span, 1.78, lerpf(from + 2.7, to - 0.25, module / float(modules)))
		_add_grilles(Vector2(from + 0.95, from + 2.5), 1.78)
	else:
		var length: float = minf(3.0, (to - from) * 0.5)
		_add_shell(Vector2(from, from + length), 1.72)
		_add_fans(from + length * 0.5 + 0.18, 2 if length < 2.6 else 3)
		_add_grilles(Vector2(from + 0.8, from + length - 0.4), 1.72)
		_add_hatch(lerpf(from + length, to, 0.32))
		_add_hatch(lerpf(from + length, to, 0.82))


## Höhe der Haube als Anteil: vorn flach ansteigend, hinten rund abfallend.
static func _rise(span: Vector2, station: float) -> float:
	var nose: float = clampf((station - span.x) / _NOSE, 0.0, 1.0)
	var tail: float = clampf((span.y - station) / _TAIL, 0.0, 1.0)
	return pow(1.0 - pow(1.0 - nose, 1.8), 0.8) * sqrt(1.0 - pow(1.0 - tail, 2.0))


func _shell_point(span: Vector2, width: float, share: float, station: float, lift: float) -> Vector3:
	var nose: float = clampf((station - span.x) / _NOSE, 0.0, 1.0)
	var half: Vector2 = Vector2(
		width * 0.5 * (1.0 - 0.12 * pow(1.0 - nose, 2.0)) + lift, (_height + 0.012) * _rise(span, station) + lift
	)
	var spot: Vector2 = SurfaceKit.superellipse(PI * (1.0 - share), half, 5.0)
	return Vector3(spot.x, _plan.shape.roof - 0.012 + spot.y, _plan.z(station))


func _add_shell(span: Vector2, width: float) -> void:
	var rows: PackedFloat32Array = []
	for share: float in [0.0, 0.03, 0.12, 0.28, 0.55, 1.0] as Array[float]:
		rows.append(span.y - share * _TAIL)
	for share: float in [1.0, 0.75, 0.55, 0.38, 0.24, 0.13, 0.05, 0.0] as Array[float]:
		rows.append(span.x + share * _NOSE)
	SurfaceKit.grid(
		_target, SurfaceKit.steps(24), rows,
		func(share: float, station: float) -> Vector3: return _shell_point(span, width, share, station, 0.0),
		_color
	)


## Dunkle Fuge quer über die Haube.
func _add_joint(span: Vector2, width: float, station: float) -> void:
	SurfaceKit.grid(
		_target, SurfaceKit.steps(24), PackedFloat32Array([station + 0.007, station - 0.007]),
		func(share: float, at: float) -> Vector3: return _shell_point(span, width, share, at, 0.0015), _DARK
	)


## Kondensatorlüfter: Flügelrad hinter einem Schutzgitter.
func _add_fans(station: float, count: int) -> void:
	const PITCH: float = 0.66
	for fan: int in count:
		var center: Vector3 = Vector3(
			0.0, _plan.spec.height, _plan.z(station + (fan - (count - 1) * 0.5) * PITCH)
		)
		var place: Transform3D = Transform3D(Basis.IDENTITY, center)
		ShapeKit.lathe(
			_target, place,
			[
				Vector2(0.0, 0.002), Vector2(0.24, 0.002), Vector2(0.246, 0.024), Vector2(0.275, 0.024),
				Vector2(0.29, 0.012), Vector2(0.292, -0.004),
			], 32, _DARK
		)
		ShapeKit.lathe(
			_target, place, [Vector2(0.0, 0.016), Vector2(0.06, 0.014), Vector2(0.066, 0.0)], 16, _GREY
		)
		for blade: int in 7:
			var turn: Basis = Basis(Vector3.UP, TAU * blade / 7.0 + fan)
			_target.add_box(
				center + turn * Vector3(0.145, 0.009, 0.0),
				turn * Basis(Vector3.RIGHT, 0.32) * Basis.from_scale(Vector3(0.082, 0.0015, 0.034)), _GREY
			)
		for ring: float in [0.1, 0.155, 0.21] as Array[float]:
			ShapeKit.lathe(
				_target, place,
				[Vector2(ring - 0.004, 0.02), Vector2(ring, 0.024), Vector2(ring + 0.004, 0.02)], 28, _GREY
			)
		for spoke: int in 3:
			_target.add_box(
				center + Vector3(0.0, 0.0225, 0.0),
				Basis(Vector3.UP, PI * spoke / 3.0) * Basis.from_scale(Vector3(0.25, 0.002, 0.004)), _GREY
			)


## Ansauggitter in den Flanken der Haube.
func _add_grilles(span: Vector2, width: float) -> void:
	var middle: float = (span.x + span.y) * 0.5
	var half: float = (span.y - span.x) * 0.5
	for side: float in [-1.0, 1.0] as Array[float]:
		_target.add_box(
			Vector3(side * width * 0.5, _plan.shape.roof + 0.1, _plan.z(middle)),
			Basis.from_scale(Vector3(0.003, 0.062, half)), _DARK
		)
		for slat: int in 4:
			_target.add_box(
				Vector3(side * (width * 0.5 + 0.003), _plan.shape.roof + 0.052 + slat * 0.032, _plan.z(middle)),
				Basis(Vector3.BACK, side * -0.5) * Basis.from_scale(Vector3(0.008, 0.006, half - 0.015)), _GREY
			)


func _add_hatch(station: float) -> void:
	var center: Vector3 = Vector3(0.0, _plan.shape.roof, _plan.z(station))
	ShapeKit.rounded_box(
		_target, Transform3D(Basis.IDENTITY, center + Vector3(0.0, 0.004, 0.0)), Vector3(0.86, 0.05, 0.86), 0.02, _DARK, 2
	)
	SurfaceKit.pebble(
		_target, Transform3D(Basis.IDENTITY, center + Vector3(0.0, 0.03, 0.0)), Vector3(0.78, 0.09, 0.78), 6.0,
		Color(0.5, 0.52, 0.53), 28, 8
	)


## Regenrinnen entlang der Dachkanten.
func _add_gutters(from: float, to: float) -> void:
	for side: float in [-1.0, 1.0] as Array[float]:
		_target.add_box(
			Vector3(side * _GUTTER_X, _plan.shape.roof, _plan.z((from + to) * 0.5)),
			Basis.from_scale(Vector3(0.011, 0.012, (to - from) * 0.5)), _color
		)


## Funk- und Ortungsantenne auf dem vorderen Dach.
func _add_antennas(station: float) -> void:
	var roof: float = _plan.shape.roof
	SurfaceKit.grid(
		_target, SurfaceKit.steps(16), SurfaceKit.steps(6),
		func(column: float, row: float) -> Vector3:
			var ring: Vector2 = SurfaceKit.superellipse(column * TAU, Vector2(0.026, 0.085) * sqrt(1.0 - row * row), 2.4)
			return Vector3(ring.x - 0.32, roof + row * 0.075, _plan.z(station) - ring.y + row * 0.05),
		_DARK
	)
	var foot: Vector3 = Vector3(0.34, roof, _plan.z(station))
	ShapeKit.lathe(
		_target, Transform3D(Basis.IDENTITY, foot),
		[Vector2(0.0, 0.03), Vector2(0.014, 0.028), Vector2(0.03, 0.01), Vector2(0.032, 0.0)], 16, _DARK
	)
	_target.add_tube(foot + Vector3(0.0, 0.02, 0.0), foot + Vector3(0.0, 0.33, 0.16), 0.0045, 0.002, 6, _DARK)
