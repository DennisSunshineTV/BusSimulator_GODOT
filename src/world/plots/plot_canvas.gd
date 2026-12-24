class_name PlotCanvas
extends RefCounted
## Oberflächen, in die alle Grundstücke einer Kachel geschrieben werden, und die Plätze der
## vorgefertigten Bauteile aus [PlotKit]. Alles wird in Weltkoordinaten angegeben und relativ
## zur Kachelecke abgelegt.

## Werte je Exemplar im Speicherformat von [member MultiMesh.buffer]: Lage und Farbe.
const STRIDE: int = 16

var origin: Vector3
## Reihenfolge wie [enum Plot.Paving].
var paving: Array[SurfaceBuilder] = []
## Mauerwerk und Holz aus dem Fassadenmaterial.
var solid: SurfaceBuilder = SurfaceBuilder.new()
## Lackierte Teile; Farbe aus den Eckpunkten.
var paint: SurfaceBuilder = SurfaceBuilder.new()
var wire: SurfaceBuilder = SurfaceBuilder.new()
var glass: SurfaceBuilder = SurfaceBuilder.new()
var lens: SurfaceBuilder = SurfaceBuilder.new()
## Exemplare je Bauteil.
var parts: Dictionary[int, PackedFloat32Array] = {}


func _init(p_origin: Vector3) -> void:
	origin = p_origin
	for _paving: int in Plot.Paving.size():
		paving.append(SurfaceBuilder.new())


func place(part: int, at: Transform3D, color: Color) -> void:
	if not parts.has(part):
		parts[part] = PackedFloat32Array()
	var basis: Basis = at.basis
	var foot: Vector3 = at.origin - origin
	parts[part].append_array([
		basis.x.x, basis.y.x, basis.z.x, foot.x, basis.x.y, basis.y.y, basis.z.y, foot.y,
		basis.x.z, basis.y.z, basis.z.z, foot.z, color.r, color.g, color.b, 1.0,
	])


## Alle Oberflächen als ein Mesh; ohne Inhalt bleibt es leer.
func to_mesh(materials: WorldMaterials) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for kind: int in Plot.Paving.size():
		paving[kind].append_to(mesh, materials.plots.paving[kind], true)
	solid.append_to(mesh, materials.facade)
	paint.append_to(mesh, materials.paint)
	wire.append_to(mesh, materials.plots.wire)
	glass.append_to(mesh, materials.glass)
	lens.append_to(mesh, materials.lamp_lens)
	return mesh


## Ergänzt die Baustoffangaben aller neuen Eckpunkte. [param top] ist die Oberkante für
## Regenfahnen, [param shade] verschiebt die Textur.
func finish(layer: BuildingStyle.Layer, shade: float, top: float = 100.0) -> void:
	var missing: int = solid.vertices.size() - floori(solid.custom.size() / 4.0)
	for _vertex: int in missing:
		solid.add_custom(Vector4(layer, shade, top, -100.0))


func block(
	center: Vector3, basis: Basis, color: Color, layer: BuildingStyle.Layer, shade: float
) -> void:
	solid.add_box(center - origin, basis, color)
	finish(layer, shade)


## Balken zwischen zwei Punkten; [param side] ist die waagerechte Querrichtung.
func beam(
	from: Vector3, to: Vector3, side: Vector3, half: Vector2, color: Color,
	layer: BuildingStyle.Layer, shade: float
) -> void:
	block(
		(from + to) * 0.5, Basis((to - from) * 0.5, Vector3.UP * half.y, side * half.x), color, layer,
		shade
	)


func painted_box(center: Vector3, basis: Basis, color: Color) -> void:
	paint.add_box(center - origin, basis, color)


func tube(from: Vector3, to: Vector3, radius: float, sides: int, color: Color) -> void:
	paint.add_tube(from - origin, to - origin, radius, radius, sides, color)


## Sichtbare Seite des senkrechten Vierecks zwischen zwei Fußpunkten; Vorderseite rechts der
## Laufrichtung, UV in Metern.
func wall_face(
	from: Vector3, to: Vector3, low: float, high: float, run: float, color: Color
) -> void:
	var length: float = Vector2(to.x - from.x, to.z - from.z).length()
	solid.add_quad(
		from + Vector3.UP * high - origin, to + Vector3.UP * high - origin,
		to + Vector3.UP * low - origin, from + Vector3.UP * low - origin,
		Rect2(run, high, length, low - high), color
	)
