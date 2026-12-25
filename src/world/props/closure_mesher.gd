class_name ClosureMesher
extends RefCounted
## Vollsperrung einer Straße nach den Richtlinien für Arbeitsstellen: Absperrschranken
## (Zeichen 600) über die ganze Breite, rote Warnleuchten und das Verbot für Fahrzeuge aller Art.

const _RED: Color = Color(0.72, 0.05, 0.06)
const _WHITE: Color = Color(0.86, 0.86, 0.84)
const _RUBBER: Color = Color(0.07, 0.07, 0.075)
const _HOUSING: Color = Color(0.09, 0.09, 0.1)
const _LENS: Color = Color(1.0, 0.16, 0.12)
## Übliche Länge einer Schranke und Überstand neben der Fahrbahn.
const _BOARD_LENGTH: float = 2.0
const _BESIDE: float = 0.7
const _FIELDS: int = 5
const _POST_HEIGHT: float = 1.12
## Oberkante und Höhe der beiden Bretter.
const _BOARDS: Array[Vector2] = [Vector2(1.06, 0.25), Vector2(0.56, 0.25)]
const _LAMPS: int = 5
const _ROUND: int = 14
const _WIDE_ROAD: float = 9.0

var _site: PropLayer.Site
var _spot: RoadSpot
## Quer zur Straße, vom ankommenden Verkehr aus nach rechts.
var _right: Vector3
var _front: Vector3
## 1, wenn die Achse der Straße in Fahrtrichtung des ankommenden Verkehrs verläuft, sonst -1.
var _turn: float
var _reach: float


## [param facing] zeigt dem Verkehr entgegen, der vor der Sperre ankommt.
func _init(site: PropLayer.Site, spot: RoadSpot, facing: Vector2) -> void:
	_site = site
	_spot = spot
	var heading: Vector3 = spot.heading()
	heading.y = 0.0
	_turn = -signf(heading.x * facing.x + heading.z * facing.y)
	_front = heading.normalized() * -_turn
	_right = _front.cross(Vector3.DOWN)
	_reach = spot.half() + _BESIDE


func build() -> void:
	var count: int = maxi(1, ceili(_reach * 2.0 / _BOARD_LENGTH))
	var length: float = _reach * 2.0 / count
	for number: int in count + 1:
		_add_post(number * length - _reach)
	for number: int in count:
		_add_boards(number * length - _reach, (number + 1) * length - _reach)
	for number: int in _LAMPS:
		_add_lamp(lerpf(-_reach + length * 0.5, _reach - length * 0.5, number / (_LAMPS - 1.0)))
	var signs: Array[float] = [0.0]
	if _reach * 2.0 > _WIDE_ROAD:
		signs = [-_reach * 0.45, _reach * 0.45]
	for side: float in signs:
		var foot: Vector3 = _place(side) + _front * 0.45
		_add_foot(foot)
		_site.signs.add_closed(foot, _front)


## Auf der Fahrbahn oder auf gleicher Höhe daneben.
func _place(side: float) -> Vector3:
	var inside: float = clampf(side, -_spot.half(), _spot.half())
	return _spot.at(0.0, inside * _turn) + _right * (side - inside)


func _add_post(side: float) -> void:
	var foot: Vector3 = _place(side)
	_add_foot(foot)
	_site.box(
		_site.metal, foot + Vector3.UP * _POST_HEIGHT * 0.5,
		Basis(_right * 0.02, Vector3.UP * _POST_HEIGHT * 0.5, _front * 0.02)
	)


## Fußplatte aus schwarzem Kunststoff.
func _add_foot(foot: Vector3) -> void:
	_site.box(
		_site.paint, foot + Vector3.UP * 0.05,
		Basis(_right * 0.2, Vector3.UP * 0.06, _front * 0.4), _RUBBER
	)


func _add_boards(from: float, to: float) -> void:
	const THICKNESS: float = 0.014
	var lift: Vector3 = Vector3.UP
	for board: Vector2 in _BOARDS:
		for field: int in _FIELDS:
			var a: Vector3 = _place(lerpf(from, to, field / float(_FIELDS)))
			var b: Vector3 = _place(lerpf(from, to, (field + 1) / float(_FIELDS)))
			_site.box(
				_site.paint, (a + b) * 0.5 + lift * (board.x - board.y * 0.5) + _front * 0.034,
				Basis((b - a) * 0.5, lift * board.y * 0.5, _front * THICKNESS),
				_RED if field % 2 == 0 else _WHITE
			)


## Rundum sichtbare Warnleuchte auf der Oberkante.
func _add_lamp(side: float) -> void:
	var foot: Vector3 = _place(side) + Vector3.UP * _BOARDS[0].x + _front * 0.034
	_site.box(
		_site.paint, foot + Vector3.UP * 0.05, Basis(_right * 0.045, Vector3.UP * 0.055, _front * 0.04), _HOUSING
	)
	var middle: Vector3 = foot + Vector3.UP * 0.2 - _site.origin
	_site.paint.add_tube(middle - _front * 0.03, middle + _front * 0.03, 0.105, 0.105, _ROUND, _HOUSING)
	for normal: Vector3 in [_front, -_front] as Array[Vector3]:
		var basis: Basis = Basis(Vector3.UP.cross(normal), Vector3.UP, normal)
		_add_disc(_site.paint, Transform3D(basis, middle + normal * 0.03), 0.105, _HOUSING)
		_add_disc(_site.lens, Transform3D(basis, middle + normal * 0.034), 0.09, _LENS)


static func _add_disc(target: SurfaceBuilder, pose: Transform3D, radius: float, color: Color) -> void:
	var rim: PackedVector2Array = []
	for step: int in _ROUND:
		rim.append(Vector2.from_angle(-TAU * step / _ROUND) * radius)
	target.add_polygon(rim, pose, color)
