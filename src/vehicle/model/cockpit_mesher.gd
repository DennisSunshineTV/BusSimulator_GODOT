class_name CockpitMesher
extends RefCounted
## Fahrerarbeitsplatz: Podest, Armaturenbrett, Schalter, Sitz und Trennwand.
##
## Höhen zählen ab dem Fahrerboden, damit derselbe Platz in Stadt- und Reisebus passt.

const WHEEL_RADIUS: float = 0.225
## Neigung der Lenkradebene gegen die Waagerechte.
const _WHEEL_TILT: float = deg_to_rad(27.0)
## Aufteilung des gemeinsamen Bildschirms: links Instrumente, rechts Bordrechner.
const CLUSTER_SHARE: float = 0.7

const _DASH: Color = Color(0.085, 0.087, 0.092)
const _DASH_LIGHT: Color = Color(0.2, 0.205, 0.215)
const _WALL: Color = Color(0.4, 0.42, 0.44)
const _BLACK: Color = Color(0.03, 0.03, 0.033)
const _STEEL: Color = Color(0.6, 0.61, 0.62)
const _DRIVER_X: float = -0.62
const _RIGHT_EDGE: float = -0.04

var _plan: BodyPlan
var _floor: float
var _parts: PartSet


static func build(plan: BodyPlan) -> PartSet:
	var mesher: CockpitMesher = CockpitMesher.new()
	mesher._plan = plan
	mesher._floor = plan.spec.driver_floor
	mesher._parts = PartSet.new()
	mesher._add_platform()
	mesher._add_dashboard()
	mesher._add_cluster()
	mesher._add_side_console()
	mesher._add_window_console()
	mesher._add_pedals()
	mesher._add_seat()
	mesher._add_partition()
	mesher._add_overhead()
	mesher._keep_behind_windscreen()
	return mesher._parts


## Schiebt alles, was vor die geneigte Frontscheibe ragen würde, dahinter.
func _keep_behind_windscreen() -> void:
	var front: BodyPanel = _plan.front
	var reach: float = _plan.z(1.1)
	for id: StringName in [PartSet.PLASTIC, PartSet.FLOOR] as Array[StringName]:
		var surface: SurfaceBuilder = _parts.on(id)
		for index: int in surface.vertices.size():
			var vertex: Vector3 = surface.vertices[index]
			if vertex.z < reach:
				var skin: Vector3 = front.point(front.at_x(vertex.x), vertex.y, -BodyShape.LINING - 0.015)
				surface.vertices[index].z = maxf(vertex.z, skin.z)


## Mitte des Lenkrads; die Drehachse ist lokal y.
static func wheel_place(plan: BodyPlan) -> Transform3D:
	return Transform3D(
		Basis(Vector3.RIGHT, _WHEEL_TILT),
		Vector3(_DRIVER_X, plan.spec.driver_floor + 0.74, plan.z(1.08))
	)


static func build_steering_wheel() -> PartSet:
	var parts: PartSet = PartSet.new()
	var target: SurfaceBuilder = parts.on(PartSet.PLASTIC)
	var rim: PackedVector3Array = []
	for step: int in 48:
		var angle: float = TAU * step / 48.0
		rim.append(Vector3(sin(angle), 0.0, cos(angle)) * WHEEL_RADIUS)
	ShapeKit.pipe(target, rim, 0.0155, 12, _BLACK, true)
	ShapeKit.lathe(
		target, Transform3D.IDENTITY,
		[
			Vector2(0.0, -0.005), Vector2(0.04, -0.007), Vector2(0.056, -0.015), Vector2(0.062, -0.035),
			Vector2(0.05, -0.08), Vector2(0.0, -0.085),
		], 28, _DASH
	)
	for degrees: float in [90.0, 270.0, 0.0] as Array[float]:
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(degrees))
		var spoke: Vector3 = turn * Vector3(0.0, -0.022, 0.14)
		ShapeKit.rounded_box(
			target, Transform3D(turn * Basis(Vector3.RIGHT, -0.13), spoke), Vector3(0.042, 0.016, 0.17),
			0.007, _DASH
		)
	# Tasten auf den Speichen.
	for side: float in [-1.0, 1.0] as Array[float]:
		for button: int in 3:
			ShapeKit.rounded_box(
				target,
				Transform3D(Basis.IDENTITY, Vector3(side * (0.098 + button * 0.024), -0.013, 0.0)),
				Vector3(0.018, 0.008, 0.02), 0.003, _DASH_LIGHT
			)
	return parts


func _at(x: float, height: float, station: float) -> Vector3:
	return Vector3(x, _floor + height, _plan.z(station))


func _box(
	material: StringName, center: Vector3, size: Vector3, radius: float, color: Color,
	frame: Basis = Basis.IDENTITY
) -> void:
	ShapeKit.rounded_box(_parts.on(material), Transform3D(frame, center), size, radius, color)


func _is_coach() -> bool:
	return _plan.spec.id == BusSpec.Id.COACH


func _add_platform() -> void:
	var low: float = BodyShape.BOTTOM + 0.02
	_box(
		PartSet.FLOOR,
		Vector3(-0.64, (_floor + low) * 0.5, _plan.z(1.14)), Vector3(1.14, _floor - low, 1.96), 0.015,
		Color(0.16, 0.165, 0.175)
	)
	_parts.on(PartSet.RAIL).add_box(
		Vector3(-0.09, _floor + 0.002, _plan.z(1.45)), Basis.from_scale(Vector3(0.018, 0.003, 0.5)),
		Color(0.92, 0.6, 0.03)
	)


## Profil in Station und Höhe quer durch den Bus gezogen.
func _extrude_across(profile: PackedVector2Array, from_x: float, to_x: float, color: Color) -> void:
	var turned: Transform3D = Transform3D(
		Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(0.0, _floor, -_plan.middle)
	)
	# In Scheiben, damit sich die Vorderkante der gerundeten Front anpassen kann.
	var slices: int = ceili((to_x - from_x) / 0.08)
	for slice: int in slices:
		ShapeKit.extrude(
			_parts.on(PartSet.PLASTIC), profile, lerpf(-to_x, -from_x, slice / float(slices)),
			lerpf(-to_x, -from_x, (slice + 1) / float(slices)), color, turned
		)
	for end: float in [from_x, to_x] as Array[float]:
		var faces_left: bool = end == from_x
		var shape: PackedVector2Array = []
		for point: Vector2 in profile:
			shape.append(point if faces_left else Vector2(-point.x, point.y))
		var place: Transform3D = Transform3D(turned.basis, turned * Vector3(0.0, 0.0, -end))
		if not faces_left:
			place.basis = Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
		_parts.on(PartSet.PLASTIC).add_polygon(shape, place, color)


func _add_dashboard() -> void:
	_extrude_across(
		[
			Vector2(0.2, 0.0), Vector2(0.2, 0.6), Vector2(0.24, 0.68), Vector2(0.34, 0.72),
			Vector2(0.56, 0.74), Vector2(0.74, 0.71), Vector2(0.82, 0.66), Vector2(0.84, 0.6),
			Vector2(0.8, 0.52), Vector2(0.62, 0.42), Vector2(0.52, 0.26), Vector2(0.5, 0.0),
		], -1.2, _RIGHT_EDGE, _DASH
	)
	# Rechte Hälfte: niedrige Abdeckung unter der Frontscheibe.
	var sill: float = _plan.windscreen_area().position.y - _floor + 0.03
	var bottom: float = _plan.spec.doors[0].bottom - _floor
	_extrude_across(
		[
			Vector2(0.14, bottom), Vector2(0.14, sill - 0.05), Vector2(0.2, sill),
			Vector2(0.44, sill - 0.01), Vector2(0.49, sill - 0.06), Vector2(0.49, bottom),
		], _RIGHT_EDGE, 1.17, _DASH_LIGHT
	)
	# Defrosterdüsen an der Scheibe.
	for slot: int in 6:
		_box(
			PartSet.PLASTIC, _at(-1.05 + slot * 0.18, 0.721, 0.33), Vector3(0.14, 0.008, 0.02), 0.003,
			_BLACK
		)
	# Lenksäule.
	var wheel: Transform3D = wheel_place(_plan)
	ShapeKit.pipe(
		_parts.on(PartSet.PLASTIC), [wheel * Vector3(0.0, -0.05, 0.0), wheel * Vector3(0.0, -0.42, 0.0)],
		0.045, 14, _DASH
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		ShapeKit.pipe(
			_parts.on(PartSet.PLASTIC),
			[wheel * Vector3(0.0, -0.09, 0.0), wheel * Vector3(side * 0.19, -0.06, -0.015)], 0.008, 8, _BLACK
		)


## Bildschirm, zum Auge des Fahrers geneigt. [param uv] wählt den Ausschnitt.
func _add_screen(center: Vector3, size: Vector2, uv: Rect2, depth: float) -> void:
	var eye: Vector3 = _plan.spec.driver_eye() - Vector3(0.0, 0.0, _plan.middle)
	var normal: Vector3 = (eye - center)
	normal.x *= 0.7
	normal = normal.normalized()
	var right: Vector3 = Vector3.UP.cross(normal).normalized()
	var frame: Basis = Basis(right, normal.cross(right), normal)
	_box(
		PartSet.PLASTIC, center - normal * depth * 0.5, Vector3(size.x + 0.04, size.y + 0.035, depth),
		0.014, _DASH, frame
	)
	var half: Vector2 = size * 0.5
	var face: Transform3D = Transform3D(frame, center + normal * 0.002)
	_parts.on(PartSet.CLUSTER).add_quad(
		face * Vector3(-half.x, half.y, 0.0), face * Vector3(half.x, half.y, 0.0),
		face * Vector3(half.x, -half.y, 0.0), face * Vector3(-half.x, -half.y, 0.0), uv
	)


func _add_cluster() -> void:
	_add_screen(
		_at(_DRIVER_X, 0.835, 0.7), Vector2(0.44, 0.165), Rect2(0.0, 0.0, CLUSTER_SHARE, 1.0), 0.09
	)
	# Blendschutz über den Instrumenten.
	_box(
		PartSet.PLASTIC, _at(_DRIVER_X, 0.957, 0.665), Vector3(0.52, 0.018, 0.13), 0.008, _BLACK,
		Basis(Vector3.RIGHT, 0.12)
	)


## Schräge Konsole rechts vom Fahrer mit Schaltern und Bordrechner.
func _add_side_console() -> void:
	var tilt: Basis = Basis(Vector3.BACK, 0.22)
	_box(PartSet.PLASTIC, _at(-0.17, 0.5, 0.98), Vector3(0.25, 0.42, 0.5), 0.03, _DASH)
	_box(PartSet.PLASTIC, _at(-0.17, 0.15, 0.98), Vector3(0.18, 0.32, 0.42), 0.02, _DASH_LIGHT)
	var top: Transform3D = Transform3D(tilt, _at(-0.175, 0.715, 1.02))
	_box(PartSet.PLASTIC, top.origin, Vector3(0.24, 0.02, 0.42), 0.008, _DASH_LIGHT, tilt)
	var colors: Array[Color] = [
		_BLACK, Color(0.02, 0.3, 0.08), _BLACK, Color(0.5, 0.35, 0.02), Color(0.5, 0.02, 0.02), _BLACK,
	]
	for row: int in 5:
		for column: int in 3:
			var key: Vector3 = top * Vector3(-0.07 + column * 0.055, 0.013, -0.05 + row * 0.046)
			_box(PartSet.PLASTIC, key, Vector3(0.042, 0.014, 0.034), 0.005, colors[(row * 2 + column) % 6], tilt)
	# Gangwahltasten R, N, D beleuchtet der Bordrechner; hier die Tastenreihe.
	_add_screen(
		_at(-0.2, 0.86, 0.78), Vector2(0.21, 0.145),
		Rect2(CLUSTER_SHARE, 0.0, 1.0 - CLUSTER_SHARE, 1.0), 0.07
	)
	# Fahrscheindrucker und Zahltisch zum Einstieg.
	_box(PartSet.PLASTIC, _at(-0.09, 0.8, 1.3), Vector3(0.2, 0.2, 0.2), 0.02, _DASH_LIGHT)
	_box(PartSet.PLASTIC, _at(-0.09, 0.905, 1.27), Vector3(0.09, 0.012, 0.01), 0.002, _BLACK)
	_box(PartSet.STEEL, _at(-0.05, 0.69, 1.55), Vector3(0.24, 0.02, 0.24), 0.008, _STEEL)


## Konsole unter dem Fahrerfenster: Türtaster und Feststellbremse.
func _add_window_console() -> void:
	_box(PartSet.PLASTIC, _at(-1.1, 0.52, 1.2), Vector3(0.2, 0.1, 0.85), 0.03, _DASH)
	for door: int in _plan.spec.doors.size():
		_box(
			PartSet.PLASTIC, _at(-1.1, 0.575, 0.88 + door * 0.055), Vector3(0.05, 0.018, 0.04), 0.008,
			Color(0.02, 0.32, 0.08)
		)
	_box(PartSet.PLASTIC, _at(-1.1, 0.575, 1.25), Vector3(0.07, 0.02, 0.1), 0.008, _BLACK)
	ShapeKit.pipe(
		_parts.on(PartSet.STEEL), [_at(-1.1, 0.57, 1.25), _at(-1.1, 0.66, 1.27)], 0.008, 8, _STEEL
	)
	_box(PartSet.PLASTIC, _at(-1.1, 0.675, 1.273), Vector3(0.028, 0.045, 0.028), 0.012, Color(0.6, 0.03, 0.02))


func _add_pedals() -> void:
	for pedal: int in 2:
		var x: float = [-0.55, -0.39][pedal]
		var size: Vector3 = [Vector3(0.1, 0.02, 0.16), Vector3(0.08, 0.02, 0.24)][pedal]
		_box(PartSet.RUBBER, _at(x, 0.12, 0.62), size, 0.008, _BLACK, Basis(Vector3.RIGHT, 0.75))
	_box(PartSet.PLASTIC, _at(-0.86, 0.06, 0.62), Vector3(0.12, 0.02, 0.26), 0.008, _DASH, Basis(Vector3.RIGHT, 0.6))


func _add_seat() -> void:
	const STATION: float = 1.62
	_box(PartSet.PLASTIC, _at(_DRIVER_X, 0.16, STATION), Vector3(0.36, 0.32, 0.36), 0.05, _DASH)
	_box(PartSet.PLASTIC, _at(_DRIVER_X, 0.34, STATION), Vector3(0.44, 0.06, 0.46), 0.025, _BLACK)
	var cover: SurfaceBuilder = _parts.on(PartSet.FABRIC)
	var tilt: Basis = Basis(Vector3.RIGHT, deg_to_rad(12.0))
	ShapeKit.rounded_box(
		cover, Transform3D(Basis(Vector3.RIGHT, 0.06), _at(_DRIVER_X, 0.43, STATION - 0.03)),
		Vector3(0.5, 0.13, 0.5), 0.055, Color.WHITE, 3
	)
	ShapeKit.rounded_box(
		cover, Transform3D(tilt, _at(_DRIVER_X, 0.78, STATION + 0.25)), Vector3(0.47, 0.62, 0.11), 0.05,
		Color.WHITE, 3
	)
	for side: float in [-1.0, 1.0] as Array[float]:
		ShapeKit.rounded_box(
			cover, Transform3D(tilt, _at(_DRIVER_X + side * 0.21, 0.76, STATION + 0.2)),
			Vector3(0.07, 0.5, 0.11), 0.034, Color.WHITE
		)
	ShapeKit.rounded_box(
		cover, Transform3D(tilt, _at(_DRIVER_X, 1.21, STATION + 0.34)), Vector3(0.28, 0.2, 0.1), 0.045,
		Color.WHITE, 3
	)
	_box(PartSet.PLASTIC, _at(_DRIVER_X + 0.27, 0.66, STATION + 0.02), Vector3(0.05, 0.045, 0.32), 0.02, _BLACK)
	# Gurt vom Holm zum Schloss.
	var belt: PackedVector3Array = [
		_at(_DRIVER_X - 0.2, 1.13, STATION + 0.26), _at(_DRIVER_X - 0.22, 0.8, STATION + 0.16),
		_at(_DRIVER_X - 0.25, 0.42, STATION + 0.1),
	]
	ShapeKit.pipe(_parts.on(PartSet.PLASTIC), belt, 0.012, 6, _BLACK)


func _add_partition() -> void:
	const STATION: float = 2.06
	var top: float = _plan.shape.roof - _floor - 0.1
	var low: float = BodyShape.BOTTOM - _floor + 0.03
	_box(
		PartSet.PLASTIC, _at(-0.64, (0.98 + low) * 0.5, STATION), Vector3(1.16, 0.98 - low, 0.035), 0.012,
		_WALL
	)
	InteriorMesher.add_glass(_parts, _at(-1.19, 1.0, STATION), _at(-0.1, top - 0.28, STATION))
	_box(
		PartSet.PLASTIC, _at(-0.6, top - 0.16, STATION), Vector3(1.06, 0.3, 0.035), 0.012, _DASH_LIGHT
	)
	_parts.on(PartSet.RAIL).add_tube(
		_at(-0.06, low, STATION), _at(-0.06, top, STATION), 0.018, 0.018, 12, Color(0.92, 0.6, 0.03)
	)
	# Kassentür zum Gang.
	_box(PartSet.PLASTIC, _at(-0.05, 0.36, 1.72), Vector3(0.03, 0.66, 0.62), 0.012, _WALL)
	# Feuerlöscher an der Trennwand.
	var extinguisher: Vector3 = _at(-0.2, 0.12, STATION + 0.09)
	ShapeKit.lathe(
		_parts.on(PartSet.PLASTIC), Transform3D(Basis.IDENTITY, extinguisher),
		[
			Vector2(0.0, 0.4), Vector2(0.018, 0.4), Vector2(0.02, 0.36), Vector2(0.05, 0.33),
			Vector2(0.066, 0.29), Vector2(0.068, 0.01), Vector2(0.06, 0.0), Vector2(0.0, 0.0),
		], 20, Color(0.62, 0.02, 0.02)
	)


func _add_overhead() -> void:
	var display: float = _plan.front_display_area().position.y - _floor
	# Sonnenrollo auf der Fahrerseite.
	ShapeKit.pipe(
		_parts.on(PartSet.PLASTIC), [_at(-1.05, display - 0.05, 0.4), _at(-0.08, display - 0.05, 0.4)],
		0.028, 12, _DASH_LIGHT
	)
	_box(
		PartSet.PLASTIC, _at(-0.565, display - 0.14, 0.375), Vector3(0.94, 0.16, 0.006), 0.002, _DASH
	)
	# Innenspiegel über dem Einstieg.
	var mirror: Transform3D = MirrorMesher.inside_place(_plan)
	_box(
		PartSet.PLASTIC, mirror * Vector3(0.0, 0.0, -0.017),
		Vector3(MirrorMesher.INSIDE_SIZE.x + 0.03, MirrorMesher.INSIDE_SIZE.y + 0.025, 0.03), 0.014,
		_BLACK, mirror.basis
	)
