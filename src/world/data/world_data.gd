class_name WorldData
extends Resource
## Vollständige Beschreibung der Spielwelt, erzeugt von [code]tools/world_import[/code].

const PATH: String = "res://data/world/ochtendung_bassenheim.res"
const FORMAT_VERSION: int = 4
## Von den Lizenzen der Quelldaten verlangte Nennung.
const ATTRIBUTION: String = (
	"Kartendaten © OpenStreetMap-Mitwirkende (ODbL 1.0, openstreetmap.org/copyright)\n"
	+ "Höhendaten: Copernicus DEM GLO-30 © DLR e.V. 2010–2014 und © Airbus Defence and Space "
	+ "GmbH 2014–2018, bereitgestellt im Rahmen von COPERNICUS durch die Europäische Union und "
	+ "die ESA; alle Rechte vorbehalten"
)

@export var format_version: int = FORMAT_VERSION
@export var attribution: String = ""
@export var origin: Vector2
## Westlich-nördliche Ecke des Rasters in Metern.
@export var grid_origin: Vector2
@export var grid_size: Vector2i
## Rasterweite in Metern.
@export var grid_step: float = 4.0
## Geländehöhen in Zentimetern über [member height_base], je zwei Byte.
@export var heights: PackedByteArray
@export var height_base: float
## Bodenart ([enum WorldTypes.Ground]) je Rasterpunkt; Bit 7: überbaut.
@export var ground: PackedByteArray
## Reihenrichtung und Frucht der Äcker, zwei Byte je Rasterpunkt, siehe [FieldCode].
@export var fields: PackedByteArray
## Grobes Gelände der weiteren Umgebung für den Horizont.
@export var horizon_heights: PackedFloat32Array
@export var horizon_origin: Vector2
@export var horizon_size: Vector2i
@export var horizon_step: float
@export var roads: Array[RoadSegment] = []
@export var junctions: Array[RoadJunction] = []
@export var buildings: Array[BuildingData] = []
@export var points: Array[WorldPoint] = []
@export var linear_features: Array[LinearFeature] = []
@export var water_areas: Array[PackedVector3Array] = []
@export var yards: Array[YardData] = []
## Freistehende Gegenstände: Ort (x, y) und Drehung (z), dazu je einer aus [enum Fixture.Kind].
@export var fixtures: PackedVector3Array
@export var fixture_kinds: PackedByteArray
@export var courts: Array[CourtData] = []
@export var bus_stops: Array[BusStop] = []
@export var bus_routes: Array[BusRoute] = []

const OCCUPIED_BIT: int = 0x80


func bounds() -> Rect2:
	return Rect2(grid_origin, Vector2(grid_size - Vector2i.ONE) * grid_step)


func height_at_cell(x: int, y: int) -> float:
	var column: int = clampi(x, 0, grid_size.x - 1)
	var row: int = clampi(y, 0, grid_size.y - 1)
	return height_base + heights.decode_u16((row * grid_size.x + column) * 2) * 0.01


## Bilinear interpolierte Geländehöhe an einer Weltposition.
func height_at(position: Vector2) -> float:
	var local: Vector2 = (position - grid_origin) / grid_step
	var column: int = floori(local.x)
	var row: int = floori(local.y)
	var fraction: Vector2 = local - Vector2(column, row)
	return lerpf(
		lerpf(height_at_cell(column, row), height_at_cell(column + 1, row), fraction.x),
		lerpf(height_at_cell(column, row + 1), height_at_cell(column + 1, row + 1), fraction.x),
		fraction.y
	)


## Höhe auf den Dreiecken des feinsten Geländemeshes; weicht in gewölbtem Gelände etwas von
## [method height_at] ab.
func surface_height_at(position: Vector2) -> float:
	var local: Vector2 = (position - grid_origin) / grid_step
	var column: int = floori(local.x)
	var row: int = floori(local.y)
	var part: Vector2 = local - Vector2(column, row)
	var near: float = height_at_cell(column, row)
	var far: float = height_at_cell(column + 1, row + 1)
	if part.x > part.y:
		var right: float = height_at_cell(column + 1, row)
		return near + (right - near) * part.x + (far - right) * part.y
	var below: float = height_at_cell(column, row + 1)
	return near + (below - near) * part.y + (far - below) * part.x


func _ground_byte(position: Vector2) -> int:
	var cell: Vector2i = Vector2i(((position - grid_origin) / grid_step).round())
	cell = cell.clamp(Vector2i.ZERO, grid_size - Vector2i.ONE)
	return ground[cell.y * grid_size.x + cell.x]


func ground_at(position: Vector2) -> WorldTypes.Ground:
	return (_ground_byte(position) & ~OCCUPIED_BIT) as WorldTypes.Ground


## Ob die Stelle von Straße oder Gebäude belegt ist.
func is_occupied(position: Vector2) -> bool:
	return _ground_byte(position) & OCCUPIED_BIT != 0
