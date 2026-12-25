class_name BuildingCanvas
extends RefCounted
## Sammelt Wände, Dächer und Öffnungen eines Gebäudes nach dem anderen in Kachelkoordinaten.

var solids: SurfaceBuilder = SurfaceBuilder.new()
var openings: SurfaceBuilder = SurfaceBuilder.new()
var origin: Vector3
## Fester Zufallswert des Gebäudes von 0 bis 1.
var shade: float

var _model: BuildingModel
var _style: BuildingStyle


func _init(p_origin: Vector3) -> void:
	origin = p_origin


func begin(model: BuildingModel) -> void:
	_model = model
	_style = model.style
	shade = (model.building.variation & 0xFFF) / 4095.0


## Punkt mit Höhe über dem Erdgeschossboden, in Kachelkoordinaten.
func place(flat: Vector2, height: float) -> Vector3:
	return Vector3(flat.x, _model.floor_height + height, flat.y) - origin


## Viereck mit Schicht; [param top] und [param plinth] sind Traufe und Sockel für die Verschmutzung.
func quad(
	a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, layer: BuildingStyle.Layer,
	color: Color, top: float = 100.0, plinth: float = -100.0
) -> void:
	solids.add_quad(a, b, c, d, uv, color)
	finish(layer, top, plinth)


## Ergänzt CUSTOM0 für alle zuletzt hinzugefügten Eckpunkte.
func finish(layer: BuildingStyle.Layer, top: float = 100.0, plinth: float = -100.0) -> void:
	while solids.custom.size() < solids.vertices.size() * 4:
		solids.add_custom(Vector4(layer + (_style.weathering - 0.5) * 0.8, shade, top, plinth))


func box(center: Vector3, basis: Basis, layer: BuildingStyle.Layer, color: Color) -> void:
	solids.add_box(center, basis, color)
	finish(layer)
