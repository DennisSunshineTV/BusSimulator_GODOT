class_name ElevationModel
extends RefCounted
## Geländehöhen aus dem Copernicus-Oberflächenmodell.
##
## Das Modell enthält Baumkronen und Dächer. Wälder werden abgesenkt, indem der
## Höhensprung am Waldrand entfernt wird, das Relief im Wald aber erhalten bleibt.
## Große Hallen werden samt Umkreis durch eine glatte Fläche ersetzt, einzelne Dächer
## verschwinden durch morphologisches Öffnen und Glätten.

## Übliche Rasterweite; das Umland rechnet gröber.
const _STEP: float = 20.0
const _SMOOTHING_PASSES: int = 3
const _FOREST_SMOOTHING_PASSES: int = 8
const _POISSON_PASSES: int = 500
const _OVER_RELAXATION: float = 1.9

var _raster: Raster
var _heights: PackedFloat32Array


func _init(
	source: GeoTiff, projection: GeoProjection, area: Rect2, step: float = _STEP
) -> void:
	_raster = Raster.new(area, step)
	_heights.resize(_raster.cell_count())
	for row: int in _raster.size.y:
		for column: int in _raster.size.x:
			var geographic: Vector2 = projection.unproject(_raster.position_of(column, row))
			_heights[row * _raster.size.x + column] = source.sample(geographic.x, geographic.y)


## Unter Hallen spannt sich das Gelände glatt zwischen den Rändern auf. [param footprints]
## enthält nur Gebäude, die mehrere Rasterpunkte bedecken.
func remove_halls(footprints: Array[PackedVector2Array]) -> void:
	# Ein Messpunkt des Höhenmodells ist 30 m breit und verschmiert die Wände entsprechend.
	const MARGIN: float = 34.0
	var mask: PackedByteArray = []
	mask.resize(_raster.cell_count())
	for footprint: PackedVector2Array in footprints:
		for grown: PackedVector2Array in Geometry2D.offset_polygon(footprint, MARGIN):
			_raster.fill_polygon(mask, grown, [], 1)
	var inner: PackedInt32Array = _inner_cells(mask)
	var level: PackedFloat32Array = []
	level.resize(inner.size())
	_relax(inner, level)


func _inner_cells(mask: PackedByteArray) -> PackedInt32Array:
	var width: int = _raster.size.x
	var inner: PackedInt32Array = []
	for row: int in range(1, _raster.size.y - 1):
		for column: int in range(1, width - 1):
			if mask[row * width + column] == 1:
				inner.append(row * width + column)
	return inner


## Löst die Poisson-Gleichung in den Zellen; ihre Nachbarn geben den Rand vor.
func _relax(inner: PackedInt32Array, divergence: PackedFloat32Array) -> void:
	var width: int = _raster.size.x
	# Auf einem groben Raster pflanzt sich der Rand mit weniger Durchgängen fort.
	for _pass: int in ceili(_POISSON_PASSES * _STEP / _raster.step):
		for index: int in inner.size():
			var cell: int = inner[index]
			var target: float = 0.25 * (
				_heights[cell - 1] + _heights[cell + 1]
				+ _heights[cell - width] + _heights[cell + width] + divergence[index]
			)
			_heights[cell] += _OVER_RELAXATION * (target - _heights[cell])


func remove_forest_canopy(forests: Array[OsmExtract.Area]) -> void:
	var mask: PackedByteArray = []
	mask.resize(_raster.cell_count())
	for forest: OsmExtract.Area in forests:
		_raster.fill_polygon(mask, forest.outer, forest.holes, 1)
	mask = _dilate(mask)
	var width: int = _raster.size.x
	var inner: PackedInt32Array = _inner_cells(mask)
	# Zielkrümmung: Differenzen über den Waldrand hinweg zählen als eben.
	var divergence: PackedFloat32Array = []
	for cell: int in inner:
		var total: float = 0.0
		for neighbor: int in [cell - 1, cell + 1, cell - width, cell + width] as Array[int]:
			if mask[neighbor] == 1:
				total += _heights[cell] - _heights[neighbor]
		divergence.append(total)
	_relax(inner, divergence)
	# Ungleich hohe Baumkronen hinterlassen Buckel, die es am Boden nicht gibt.
	for _pass: int in _FOREST_SMOOTHING_PASSES:
		var smooth: PackedFloat32Array = _blur(_heights)
		for cell: int in inner:
			_heights[cell] = smooth[cell]


## Entfernt Dächer (Öffnen mit einem Rasterpunkt Radius) und Messrauschen.
func remove_buildings() -> void:
	_heights = _filter_extreme(_filter_extreme(_heights, true), false)
	for _pass: int in _SMOOTHING_PASSES:
		_heights = _blur(_heights)


## Kubisch interpoliert (B-Spline), damit keine Rasterkanten sichtbar werden.
func height_at(position: Vector2) -> float:
	var local: Vector2 = (position - _raster.origin) / _raster.step
	var column: int = floori(local.x)
	var row: int = floori(local.y)
	var weights_x: Vector4 = _spline_weights(local.x - column)
	var weights_y: Vector4 = _spline_weights(local.y - row)
	var total: float = 0.0
	for j: int in 4:
		var line: int = clampi(row + j - 1, 0, _raster.size.y - 1) * _raster.size.x
		var sum: float = 0.0
		for i: int in 4:
			sum += _heights[line + clampi(column + i - 1, 0, _raster.size.x - 1)] * weights_x[i]
		total += sum * weights_y[j]
	return total


## Füllt eine ganze Rasterzeile. Die Y-Richtung wird dabei nur einmal ausgewertet.
func sample_row(
	start: Vector2, step: float, count: int, target: PackedFloat32Array, target_row: int
) -> void:
	var width: int = _raster.size.x
	var local: Vector2 = (start - _raster.origin) / _raster.step
	var row: int = floori(local.y)
	var weights: Vector4 = _spline_weights(local.y - row)
	var line: PackedFloat32Array = []
	line.resize(width)
	for j: int in 4:
		var offset: int = clampi(row + j - 1, 0, _raster.size.y - 1) * width
		var weight: float = weights[j]
		for column: int in width:
			line[column] += _heights[offset + column] * weight
	var at: int = target_row * count
	for index: int in count:
		var x: float = local.x + index * step / _raster.step
		var column: int = clampi(floori(x), 1, width - 3)
		var w: Vector4 = _spline_weights(x - column)
		target[at + index] = (
			line[column - 1] * w.x + line[column] * w.y + line[column + 1] * w.z + line[column + 2] * w.w
		)


static func _spline_weights(t: float) -> Vector4:
	var s: float = 1.0 - t
	return Vector4(
		s * s * s,
		3.0 * t * t * t - 6.0 * t * t + 4.0,
		3.0 * s * s * s - 6.0 * s * s + 4.0,
		t * t * t
	) / 6.0


func _dilate(mask: PackedByteArray) -> PackedByteArray:
	var result: PackedByteArray = mask.duplicate()
	var width: int = _raster.size.x
	for row: int in range(1, _raster.size.y - 1):
		for column: int in range(1, width - 1):
			var cell: int = row * width + column
			if mask[cell - 1] + mask[cell + 1] + mask[cell - width] + mask[cell + width] > 0:
				result[cell] = 1
	return result


func _filter_extreme(source: PackedFloat32Array, lowest: bool) -> PackedFloat32Array:
	var result: PackedFloat32Array = source.duplicate()
	var width: int = _raster.size.x
	for row: int in range(1, _raster.size.y - 1):
		for column: int in range(1, width - 1):
			var cell: int = row * width + column
			var value: float = source[cell]
			for neighbor: int in [cell - 1, cell + 1, cell - width, cell + width] as Array[int]:
				value = minf(value, source[neighbor]) if lowest else maxf(value, source[neighbor])
			result[cell] = value
	return result


func _blur(source: PackedFloat32Array) -> PackedFloat32Array:
	var result: PackedFloat32Array = source.duplicate()
	var width: int = _raster.size.x
	for row: int in range(1, _raster.size.y - 1):
		for column: int in range(1, width - 1):
			var cell: int = row * width + column
			result[cell] = source[cell] * 0.5 + 0.125 * (
				source[cell - 1] + source[cell + 1] + source[cell - width] + source[cell + width]
			)
	return result
