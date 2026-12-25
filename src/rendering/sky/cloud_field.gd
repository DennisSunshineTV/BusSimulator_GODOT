class_name CloudField
extends RefCounted
## Räumliches Rauschen der Wolken. Der Himmelsshader zeichnet daraus die Wolken, die CPU
## fragt damit ab, ob gerade eine Wolke vor der Sonne steht.
##
## Formeln und Maße müssen mit [code]sky.gdshader[/code] übereinstimmen.

const SIZE: int = 64
const DETAIL_SIZE: int = 32
const BASE_HEIGHT: float = 1300.0
## Kantenlänge, nach der sich das Rauschen wiederholt.
const SPAN: float = 9500.0
const EXTINCTION: float = 0.032
const _BEND_FROM: float = 9000.0
const _BEND: float = 90000.0

static var _shared: CloudField

var shape: ImageTexture3D = ImageTexture3D.new()
var detail: ImageTexture3D = ImageTexture3D.new()

var _values: PackedByteArray = []


static func shared() -> CloudField:
	if _shared == null:
		_shared = CloudField.new()
		_shared._create()
	return _shared


func _create() -> void:
	var billow: FastNoiseLite = FastNoiseLite.new()
	billow.seed = 811
	billow.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	billow.frequency = 3.6 / SIZE
	billow.fractal_octaves = 4
	billow.fractal_gain = 0.48
	_values = _equalized(billow, SIZE)
	_fill(shape, _values, SIZE)

	var cells: FastNoiseLite = FastNoiseLite.new()
	cells.seed = 812
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.frequency = 5.0 / DETAIL_SIZE
	cells.fractal_octaves = 3
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	_fill(detail, _equalized(cells, DETAIL_SIZE), DETAIL_SIZE)


static func _fill(texture: ImageTexture3D, values: PackedByteArray, size: int) -> void:
	var layers: Array[Image] = []
	for z: int in size:
		layers.append(Image.create_from_data(
			size, size, false, Image.FORMAT_L8, values.slice(z * size * size, (z + 1) * size * size)
		))
	texture.create(Image.FORMAT_L8, size, size, size, false, layers)


## Rauschwürfel mit gleichmäßig von 0 bis 1 verteilten Werten. Damit entspricht der
## Schwellwert für Wolken genau dem gewünschten Bedeckungsgrad.
static func _equalized(noise: FastNoiseLite, size: int) -> PackedByteArray:
	var values: PackedByteArray = []
	for slice: Image in noise.get_seamless_image_3d(size, size, size, false, 0.25):
		values.append_array(slice.get_data())
	var counts: PackedInt32Array = []
	counts.resize(256)
	for value: int in values:
		counts[value] += 1
	var ranks: PackedByteArray = []
	ranks.resize(256)
	var below: int = 0
	for value: int in 256:
		ranks[value] = floori(255.0 * (below + counts[value] * 0.5) / values.size())
		below += counts[value]
	for index: int in values.size():
		values[index] = ranks[values[index]]
	return values


static func thickness(depth: float) -> float:
	return lerpf(500.0, 1900.0, depth)


## Seitliche Verschiebung des Musters in der Entfernung [param away]. Ohne sie stünden seine
## Wiederholungen zum Horizont hin für den Betrachter genau hintereinander.
static func bend(direction: Vector3, away: float) -> Vector2:
	var beyond: float = maxf(away - _BEND_FROM, 0.0)
	return Vector2(-direction.z, direction.x) * beyond * beyond / _BEND


## Trübung innerhalb der Wolken je Meter.
static func extinction(depth: float) -> float:
	return EXTINCTION * lerpf(0.35, 1.0, depth)


## Anteil des Lichts, der aus [param direction] durch die Wolken zum Ort [param place] kommt.
func transmittance(
	place: Vector2, direction: Vector3, cover: float, depth: float, drift: Vector2
) -> float:
	const STEPS: int = 8
	if cover <= 0.01 or direction.y < 0.02:
		return 1.0 - cover * 0.9
	var height: float = thickness(depth)
	var length: float = minf(height / direction.y, height * 4.0)
	var from: float = BASE_HEIGHT / direction.y
	var start: Vector3 = Vector3(place.x, 0.0, place.y) + direction * from
	var shifted: Vector2 = drift - bend(direction, from)
	var optical: float = 0.0
	for step: int in STEPS:
		var along: float = (step + 0.5) / STEPS
		var point: Vector3 = start + direction * length * along
		var lifted: Vector3 = Vector3(point.x - shifted.x, point.y - BASE_HEIGHT, point.z - shifted.y)
		optical += _density(lifted, along, cover)
	return exp(-optical * length / STEPS * extinction(depth))


func _density(point: Vector3, height: float, cover: float) -> float:
	var profile: float = smoothstep(0.0, 0.12, height) * (
		1.0 - smoothstep(lerpf(0.25, 0.75, cover), 1.0, height)
	)
	return clampf((_sample(point / SPAN) - 1.0 + cover * profile) / 0.3, 0.0, 1.0)


func _sample(at: Vector3) -> float:
	var cell: Vector3 = at * SIZE - Vector3.ONE * 0.5
	var low: Vector3i = Vector3i(cell.floor())
	var part: Vector3 = cell - cell.floor()
	var total: float = 0.0
	for corner: int in 8:
		var offset: Vector3i = Vector3i(corner & 1, (corner >> 1) & 1, corner >> 2)
		var weight: float = (
			(part.x if offset.x == 1 else 1.0 - part.x)
			* (part.y if offset.y == 1 else 1.0 - part.y)
			* (part.z if offset.z == 1 else 1.0 - part.z)
		)
		var spot: Vector3i = low + offset
		total += weight * _values[
			(posmod(spot.z, SIZE) * SIZE + posmod(spot.y, SIZE)) * SIZE + posmod(spot.x, SIZE)
		]
	return total / 255.0
