class_name CabKit
extends RefCounted
## Maße und Hilfen des Fahrerplatzes. Höhen zählen ab dem Fahrerboden, damit derselbe Platz in
## Stadt- und Reisebus passt.

const DRIVER_X: float = -0.62
## Linke und rechte Kante des Armaturenbretts.
const LEFT: float = -1.2
const RIGHT: float = -0.03
## Aufteilung des gemeinsamen Bildschirms: links Instrumente, rechts Bordrechner.
const CLUSTER_SHARE: float = 0.7

const DASH: Color = Color(0.105, 0.107, 0.112)
const DASH_LOW: Color = Color(0.24, 0.245, 0.255)
const PANEL: Color = Color(0.065, 0.067, 0.071)
const KEY: Color = Color(0.045, 0.046, 0.05)
const BLACK: Color = Color(0.03, 0.03, 0.033)
const WALL: Color = Color(0.4, 0.42, 0.44)
const STEEL: Color = Color(0.6, 0.61, 0.62)
const YELLOW: Color = Color(0.92, 0.6, 0.03)

var plan: BodyPlan
var parts: PartSet
var floor_y: float


func _init(p_plan: BodyPlan, p_parts: PartSet) -> void:
	plan = p_plan
	parts = p_parts
	floor_y = p_plan.spec.driver_floor


func on(material: StringName) -> SurfaceBuilder:
	return parts.on(material)


func at(x: float, height: float, station: float) -> Vector3:
	return Vector3(x, floor_y + height, plan.z(station))


func eye() -> Vector3:
	return plan.spec.driver_eye() - Vector3(0.0, 0.0, plan.middle)


func box(
	material: StringName, center: Vector3, size: Vector3, radius: float, color: Color,
	frame: Basis = Basis.IDENTITY
) -> void:
	ShapeKit.rounded_box(parts.on(material), Transform3D(frame, center), size, radius, color)


## Ebene an einem Ort, deren Normale (z) zwischen oben (0) und dem Auge des Fahrers (1) liegt.
func facing(center: Vector3, share: float) -> Transform3D:
	var normal: Vector3 = Vector3.UP.slerp((eye() - center).normalized(), share)
	var right: Vector3 = Vector3.UP.cross(normal).normalized()
	return Transform3D(Basis(right, normal.cross(right), normal), center)
