class_name DetailCanvas
extends PartCanvas
## Leinwand für die Details an Gebäuden. Was von einem Bauteil auch aus der Ferne zu sehen ist,
## gehört zur ganzen Kachel; seine Kanten und Rundungen kommen nur in der Nähe hinzu.

## Teilstücke der Kachel je Achse.
const _CELLS: int = 2
## Anteil des Rohrs, den die Streifen in seinem Inneren ausfüllen.
const _CORE: float = 0.9

## Sichtseiten flacher Leisten und Rahmen; sie werfen keinen Schatten.
var trim: SurfaceBuilder = SurfaceBuilder.new()

var _near: Array[PartCanvas] = []


func _init(p_origin: Vector3) -> void:
	super(p_origin)
	for _cell: int in _CELLS * _CELLS:
		_near.append(PartCanvas.new(p_origin))


## Flache Leiste an einer Wand, x und y in der Wandebene, z nach außen. [param seen] nennt die
## Seiten, die auch aus der Ferne zählen.
func add_trim(
	center: Vector3, basis: Basis, color: Color, layer: BuildingStyle.Layer, shade: float,
	seen: int = SurfaceBuilder.FRONT
) -> void:
	trim.add_box(center - origin, basis, color, SurfaceBuilder.ALL & ~seen)
	describe(trim, layer, shade)
	_cell_at(center).block(center, basis, color, layer, shade, seen | SurfaceBuilder.BACK)


## Rohr: rund in der Nähe, aus der Ferne zwei gekreuzte Streifen in seinem Inneren.
func add_pipe(from: Vector3, to: Vector3, radius: float, color: Color) -> void:
	CoarseBuilder.add_strips(
		paint, from - origin, to - origin, Vector2.ONE * radius * _CORE, color
	)
	_cell_at((from + to) * 0.5).tube(from, to, radius, 8, color)


## Kleinteil aus Metall, nur aus der Nähe zu sehen.
func add_fitting(center: Vector3, basis: Basis, color: Color) -> void:
	_cell_at(center).painted_box(center, basis, color)


func _cell_at(spot: Vector3) -> PartCanvas:
	const WIDTH: float = WorldStreamer.TILE_SIZE / _CELLS
	var column: int = clampi(floori((spot.x - origin.x) / WIDTH), 0, _CELLS - 1)
	var row: int = clampi(floori((spot.z - origin.z) / WIDTH), 0, _CELLS - 1)
	return _near[row * _CELLS + column]


func to_mesh(materials: WorldMaterials) -> TileMesh:
	var mesh: TileMesh = super(materials)
	mesh.add_flat(trim, materials.facade)
	for cell: PartCanvas in _near:
		mesh.add_near({ materials.facade: cell.solid, materials.paint: cell.paint })
	return mesh
