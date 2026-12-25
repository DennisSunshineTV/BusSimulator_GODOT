class_name PartSorter
extends RefCounted
## Verteilt die Exemplare aus einem [PartAtlas] auf Zeichenaufrufe. Die genauen Formen stehen je
## Teilstück der Kachel für sich, damit nur die Umgebung der Kamera sie zeichnet; die schlichten
## teilt sich die ganze Kachel.

## Teilstücke der Kachel je Achse für die genauen Formen und für deren Schatten.
const _CELLS: int = 2
const _SHADOW_CELLS: int = 4


## Fertiger Zeichenaufruf einer Kachel.
class Batch:
	extends RefCounted
	var instances: MultiMesh
	var material: ShaderMaterial
	var shadow: GeometryInstance3D.ShadowCastingSetting
	## Genaue Formen enden in dieser Entfernung; 0 = immer zu sehen.
	var reach: float
	var is_distant: bool


var _atlas: PartAtlas
## Die freien Werte sind eine Farbe, sonst reicht der Shader sie durch.
var _with_colors: bool
var _batches: Array[Batch] = []


func _init(atlas: PartAtlas, with_colors: bool) -> void:
	_atlas = atlas
	_with_colors = with_colors


## Zeichenaufrufe einer Kachel für die Exemplare in [param placed] (Teil → Werte wie in
## [PartBatches]).
static func collect(atlas: PartAtlas, placed: Dictionary[int, PackedFloat32Array]) -> Array[Batch]:
	var sorter: PartSorter = PartSorter.new(atlas, true)
	for cell: Dictionary[int, PackedFloat32Array] in _split(placed, _CELLS):
		sorter._add_colors(cell, PartAtlas.Form.NEAR)
	for cell: Dictionary[int, PackedFloat32Array] in _split(placed, _SHADOW_CELLS):
		sorter._add_shadow(cell, PartAtlas.Form.NEAR)
	sorter._add_colors(placed, PartAtlas.Form.FAR)
	sorter._add_shadow(placed, PartAtlas.Form.FAR)
	return sorter._batches


## Dasselbe für ein Stück, dessen Teile in jeder Entfernung gleich aussehen.
static func collect_whole(
	atlas: PartAtlas, placed: Dictionary[int, PackedFloat32Array], with_colors: bool = true
) -> Array[Batch]:
	var sorter: PartSorter = PartSorter.new(atlas, with_colors)
	sorter._add_colors(placed, PartAtlas.Form.WHOLE)
	sorter._add_shadow(placed, PartAtlas.Form.WHOLE)
	return sorter._batches


## Verteilt die Exemplare auf Teilstücke der Kachel, [param cells] je Achse.
static func _split(placed: Dictionary[int, PackedFloat32Array], cells: int) -> Array[Dictionary]:
	var width: float = WorldStreamer.TILE_SIZE / cells
	var result: Array[Dictionary] = []
	for _cell: int in cells * cells:
		result.append({} as Dictionary[int, PackedFloat32Array])
	for part: int in placed:
		var values: PackedFloat32Array = placed[part]
		for at: int in range(0, values.size(), PartBatches.STRIDE):
			var column: int = clampi(floori(values[at + 3] / width), 0, cells - 1)
			var row: int = clampi(floori(values[at + 11] / width), 0, cells - 1)
			var cell: Dictionary[int, PackedFloat32Array] = result[row * cells + column]
			if not cell.has(part):
				cell[part] = PackedFloat32Array()
			cell[part].append_array(values.slice(at, at + PartBatches.STRIDE))
	return result


## Ein Zeichenaufruf je Material.
func _add_colors(placed: Dictionary[int, PackedFloat32Array], form: PartAtlas.Form) -> void:
	var buffers: Dictionary[int, PackedFloat32Array] = {}
	for part: int in placed:
		var is_fine: bool = _atlas.role_of(part) == PartAtlas.Role.FINE
		for span: PartAtlas.Span in _atlas.spans_of(part, form):
			var target: PackedFloat32Array = buffers.get(span.material, PackedFloat32Array())
			target.append_array(expand(placed[part], span, is_fine))
			buffers[span.material] = target
	var bounds: AABB = _bounds_of(placed, form)
	for slot: int in buffers:
		var batch: Batch = _create_batch(buffers[slot], bounds)
		batch.reach = PartAtlas.NEAR_RANGE if form == PartAtlas.Form.NEAR else 0.0
		batch.material = _atlas.material_at(slot, form)
		if _atlas.is_rigid(slot):
			batch.shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Ein Zeichenaufruf für den Schatten aller festen Teile, gleich aus welchem Material.
func _add_shadow(placed: Dictionary[int, PackedFloat32Array], form: PartAtlas.Form) -> void:
	var values: PackedFloat32Array = []
	for part: int in placed:
		if _atlas.role_of(part) != PartAtlas.Role.SOLID:
			continue
		for span: PartAtlas.Span in _atlas.spans_of(part, form):
			if _atlas.is_rigid(span.material):
				values.append_array(expand(placed[part], span))
	if values.is_empty():
		return
	var batch: Batch = _create_batch(values, _bounds_of(placed, form))
	batch.reach = PartAtlas.SHADOW_RANGE if form == PartAtlas.Form.NEAR else 0.0
	batch.is_distant = form == PartAtlas.Form.FAR
	batch.material = _atlas.shadow_material(form)
	batch.shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _create_batch(values: PackedFloat32Array, bounds: AABB) -> Batch:
	var batch: Batch = Batch.new()
	batch.shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	batch.instances = NearInstances.create_multimesh(_atlas.mesh(), _with_colors)
	batch.instances.custom_aabb = bounds
	batch.instances.instance_count = floori(values.size() / float(PartBatches.STRIDE))
	batch.instances.buffer = values
	_batches.append(batch)
	return batch


## Jedes Exemplar in [param source] einmal je Splitter, mit dessen Nummer im letzten Wert.
## Kleinteile bekommen sie als -1 - Nummer.
static func expand(
	source: PackedFloat32Array, span: PartAtlas.Span, is_fine: bool = false
) -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for splinter: int in range(span.first, span.first + span.count):
		for last: int in range(PartBatches.STRIDE - 1, source.size(), PartBatches.STRIDE):
			source[last] = -1.0 - splinter if is_fine else float(splinter)
		result.append_array(source)
	return result


## Umfasst alle Exemplare; Drehung und Dehnung werden großzügig abgeschätzt.
func _bounds_of(placed: Dictionary[int, PackedFloat32Array], form: PartAtlas.Form) -> AABB:
	var low: Vector3 = Vector3.INF
	var high: Vector3 = -Vector3.INF
	for part: int in placed:
		if _atlas.spans_of(part, form).is_empty():
			continue
		var extent: AABB = _atlas.bounds_of(part)
		var reach: float = maxf(extent.position.length(), extent.end.length())
		var values: PackedFloat32Array = placed[part]
		for at: int in range(0, values.size(), PartBatches.STRIDE):
			var stretch: float = 0.0
			for value: int in 11:
				if value % 4 < 3:
					stretch = maxf(stretch, absf(values[at + value]))
			var margin: Vector3 = Vector3.ONE * reach * stretch * 1.5
			var foot: Vector3 = Vector3(values[at + 3], values[at + 7], values[at + 11])
			low = low.min(foot - margin)
			high = high.max(foot + margin)
	return AABB(low, high - low)


## Hängt die Zeichenaufrufe als Knoten an die Kachel.
static func add_nodes(parent: Node3D, batches: Array[Batch]) -> void:
	for batch: Batch in batches:
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.multimesh = batch.instances
		node.material_override = batch.material
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.cast_shadow = batch.shadow
		if batch.reach > 0.0:
			# Gemessen wird bis zur Mitte des Teilstücks.
			node.visibility_range_end = batch.reach + batch.instances.custom_aabb.size.length() * 0.5
		var is_shadow: bool = batch.shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if is_shadow and batch.is_distant:
			node.layers = RenderLayers.DISTANT_SHADOW
		elif batch.reach > 0.0 and not is_shadow:
			node.layers = RenderLayers.DETAIL
		parent.add_child(node)
