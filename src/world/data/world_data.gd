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

var _copies: Dictionary[int, WorldData] = {}
var _copies_mutex: Mutex = Mutex.new()


## Eigenes Objekt für den laufenden Thread, das dieselben Daten zeigt. Godot sperrt ein Objekt bei
## jedem Aufruf kurz; an einem gemeinsamen stünden sich Kachelaufträge gegenseitig im Weg.
func local() -> WorldData:
	var thread: int = OS.get_thread_caller_id()
	_copies_mutex.lock()
	if not _copies.has(thread):
		_copies[thread] = duplicate()
	var copy: WorldData = _copies[thread]
	_copies_mutex.unlock()
	return copy


func bounds() -> Rect2:
	return Rect2(grid_origin, Vector2(grid_size - Vector2i.ONE) * grid_step)


func height_at_cell(x: int, y: int) -> float:
	var column: int = clampi(x, 0, grid_size.x - 1)
	var row: int = clampi(y, 0, grid_size.y - 1)
	return height_base + heights.decode_u16((row * grid_size.x + column) * 2) * 0.01


## Bilinear interpolierte Geländehöhe an einer Weltposition.
func height_at(position: Vector2) -> float:
	var x: float = clampf((position.x - grid_origin.x) / grid_step, 0.0, grid_size.x - 1.001)
	var y: float = clampf((position.y - grid_origin.y) / grid_step, 0.0, grid_size.y - 1.001)
	var column: int = int(x)
	var row: int = int(y)
	var near: int = (row * grid_size.x + column) * 2
	var far: int = near + grid_size.x * 2
	return height_base + 0.01 * lerpf(
		lerpf(heights.decode_u16(near), heights.decode_u16(near + 2), x - column),
		lerpf(heights.decode_u16(far), heights.decode_u16(far + 2), x - column), y - row
	)


## Höhe auf den Dreiecken des feinsten Geländemeshes; weicht in gewölbtem Gelände etwas von
## [method height_at] ab.
func surface_height_at(position: Vector2) -> float:
	var x: float = clampf((position.x - grid_origin.x) / grid_step, 0.0, grid_size.x - 1.001)
	var y: float = clampf((position.y - grid_origin.y) / grid_step, 0.0, grid_size.y - 1.001)
	var column: int = int(x)
	var row: int = int(y)
	var cell: int = (row * grid_size.x + column) * 2
	var below: int = cell + grid_size.x * 2
	var near: int = heights.decode_u16(cell)
	var far: int = heights.decode_u16(below + 2)
	var across: float = x - column
	var down: float = y - row
	if across > down:
		var right: int = heights.decode_u16(cell + 2)
		return height_base + 0.01 * (near + (right - near) * across + (far - right) * down)
	var left: int = heights.decode_u16(below)
	return height_base + 0.01 * (near + (left - near) * down + (far - left) * across)


func _ground_byte(position: Vector2) -> int:
	var cell: Vector2i = Vector2i(((position - grid_origin) / grid_step).round())
	cell = cell.clamp(Vector2i.ZERO, grid_size - Vector2i.ONE)
	return ground[cell.y * grid_size.x + cell.x]


func ground_at(position: Vector2) -> WorldTypes.Ground:
	return (_ground_byte(position) & ~OCCUPIED_BIT) as WorldTypes.Ground


## Ob die Stelle von Straße oder Gebäude belegt ist.
func is_occupied(position: Vector2) -> bool:
	return _ground_byte(position) & OCCUPIED_BIT != 0
