class_name InteriorCanvas
extends RefCounted
## Sammelt alles, woraus ein Raum entsteht: Flächen, Glas, Waren, Kollision, Schriften und Plätze
## für Menschen. Für Hintergrundthreads geeignet.

## Muster einer Fläche, siehe interior_surface.gdshader.
enum Look { PAINT, TILES, PLANKS, CARPET, CEILING, METAL, CONCRETE, CLOTH, SCREEN, WOOD, BRICK, GLOW }


## Platz für einen Menschen; mit [member goal] geht er zwischen beiden Orten hin und her.
class Spot:
	extends RefCounted
	var place: Transform3D
	var is_staff: bool = false
	var is_seated: bool = false
	var goal: Vector3 = Vector3.INF


var solid: SurfaceBuilder = SurfaceBuilder.new()
var glass: SurfaceBuilder = SurfaceBuilder.new()
var goods: Goods = Goods.new()
var blocks: Array[Transform3D] = []
var block_sizes: PackedVector3Array = []
var labels: Array[LabelSpec] = []
var spots: Array[Spot] = []
var random: RandomNumberGenerator = RandomNumberGenerator.new()


## Ordnet alle seit dem letzten Aufruf ergänzten Punkte einem Muster zu.
func finish(look: Look, gloss: float = 0.3) -> void:
	var first: int = solid.second_uvs.size()
	solid.second_uvs.resize(solid.vertices.size())
	for index: int in range(first, solid.vertices.size()):
		solid.second_uvs[index] = Vector2(look, gloss)


## Quader im Bezug eines Möbels; [param center] und [param size] in Metern.
func box(
	at: Transform3D, center: Vector3, size: Vector3, color: Color, look: Look = Look.PAINT, gloss: float = 0.3,
	hidden: int = SurfaceBuilder.BELOW
) -> void:
	solid.add_box(at * center, at.basis * Basis.from_scale(size * 0.5), color, hidden)
	finish(look, gloss)


func tube(at: Transform3D, from: Vector3, to: Vector3, radius: float, color: Color, look: Look = Look.METAL) -> void:
	solid.add_tube(at * from, at * to, radius, radius, 8, color)
	finish(look, 0.6)


## Drehkörper, Profil (Radius, Höhe) von oben nach unten.
func turned(
	at: Transform3D, center: Vector3, profile: PackedVector2Array, color: Color, look: Look = Look.PAINT,
	gloss: float = 0.4
) -> void:
	ShapeKit.lathe(solid, Transform3D(at.basis, at * center), profile, 14, color)
	finish(look, gloss)


func pane(at: Transform3D, center: Vector3, size: Vector3) -> void:
	glass.add_box(at * center, at.basis * Basis.from_scale(size * 0.5))


## Unsichtbarer Quader, an dem Menschen nicht vorbeikommen.
func obstruct(at: Transform3D, center: Vector3, size: Vector3) -> void:
	blocks.append(Transform3D(at.basis, at * center))
	block_sizes.append(size)


func label(at: Transform3D, center: Vector3, text: String, letter: float, width: float, color: Color) -> void:
	labels.append(LabelSpec.create(text, at * center, at.basis, letter, width, color))


func spot(
	at: Transform3D, offset: Vector3, faces_back: bool = false, is_staff: bool = false, is_seated: bool = false
) -> Spot:
	var result: Spot = Spot.new()
	var turned_basis: Basis = at.basis if faces_back else at.basis.rotated(Vector3.UP, PI)
	result.place = Transform3D(turned_basis, at * offset)
	result.is_staff = is_staff
	result.is_seated = is_seated
	spots.append(result)
	return result


func pick(colors: PackedColorArray) -> Color:
	return colors[random.randi() % colors.size()]
