class_name PartCanvas
extends RefCounted
## Oberflächen je Material, in die Bauteile einer Kachel geschrieben werden, dazu die Plätze
## vorgefertigter Teile. Alles wird in Weltkoordinaten angegeben und relativ zur Kachelecke
## abgelegt.

var origin: Vector3
## Mauerwerk, Putz und Holz aus dem Fassadenmaterial.
var solid: SurfaceBuilder = SurfaceBuilder.new()
## Lackierte Teile; Farbe aus den Eckpunkten.
var paint: SurfaceBuilder = SurfaceBuilder.new()
var glass: SurfaceBuilder = SurfaceBuilder.new()
var lens: SurfaceBuilder = SurfaceBuilder.new()
var parts: PartBatches = PartBatches.new()


func _init(p_origin: Vector3) -> void:
	origin = p_origin


## Oberflächen, die auch vorgefertigte Teile haben dürfen.
func surfaces(materials: WorldMaterials) -> Dictionary[ShaderMaterial, SurfaceBuilder]:
	return {
		materials.facade: solid, materials.paint: paint, materials.glass: glass, materials.lamp_lens: lens,
	}


## Alle Oberflächen als ein Mesh; ohne Inhalt bleibt es leer.
func to_mesh(materials: WorldMaterials) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var content: Dictionary[ShaderMaterial, SurfaceBuilder] = surfaces(materials)
	for material: ShaderMaterial in content:
		content[material].append_to(mesh, material)
	return mesh


func place(part: int, at: Transform3D, color: Color = Color.WHITE) -> void:
	parts.place(part, Transform3D(at.basis, at.origin - origin), color)


## Ergänzt die Baustoffangaben aller neuen Eckpunkte. [param top] ist die Oberkante für
## Regenfahnen, [param shade] verschiebt die Textur.
func finish(layer: BuildingStyle.Layer, shade: float, top: float = 100.0) -> void:
	var missing: int = solid.vertices.size() - floori(solid.custom.size() / 4.0)
	for _vertex: int in missing:
		solid.add_custom(Vector4(layer, shade, top, -100.0))


## Quader aus einem Baustoff; [param hidden] siehe [method SurfaceBuilder.add_box].
func block(
	center: Vector3, basis: Basis, color: Color, layer: BuildingStyle.Layer, shade: float,
	hidden: int = 0
) -> void:
	solid.add_box(center - origin, basis, color, hidden)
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
