class_name NearTrees
extends Node3D
## Bäume einer Kachel mit allen Zweigen. Nur der Umkreis der Kamera wird gezeichnet; die
## Auswahl rückt in kleinen Schritten mit.

const _STEP: float = 5.0

var _batches: Dictionary[Vector3i, TreePlacer.Batch]
var _parts: int
var _library: VegetationLibrary
var _instances: Dictionary[int, MultiMeshInstance3D] = {}
var _last_eye: Vector2 = Vector2.INF
var _last_range: float = 0.0


func _init(
	batches: Dictionary[Vector3i, TreePlacer.Batch], parts: int, library: VegetationLibrary
) -> void:
	_batches = batches
	_parts = parts
	_library = library


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var offset: Vector3 = camera.global_position - global_position
	var eye: Vector2 = Vector2(offset.x, offset.z)
	if eye.distance_to(_last_eye) > _STEP or not is_equal_approx(_last_range, _library.full_range()):
		_last_eye = eye
		_last_range = _library.full_range()
		_select(eye, _last_range + VegetationLibrary.FADE + _STEP)


func _select(eye: Vector2, reach: float) -> void:
	var buffers: Dictionary[int, PackedFloat32Array] = {}
	var size: float = WorldStreamer.TILE_SIZE / _parts
	for key: Vector3i in _batches:
		var cell: Rect2 = Rect2(Vector2(key.x, key.y) * size, Vector2(size, size))
		if eye.clamp(cell.position, cell.end).distance_to(eye) > reach:
			continue
		var collected: PackedFloat32Array = buffers.get(key.z, PackedFloat32Array())
		collected.append_array(_batches[key].buffer)
		buffers[key.z] = collected
	for kind: int in _instances:
		if not buffers.has(kind):
			_instances[kind].visible = false
	for kind: int in buffers:
		if not _instances.has(kind):
			_instances[kind] = _create_instance(kind)
		var node: MultiMeshInstance3D = _instances[kind]
		var data: PackedFloat32Array = buffers[kind]
		node.multimesh.instance_count = floori(data.size() / float(TreePlacer.Batch.STRIDE))
		node.multimesh.buffer = data
		node.visible = true


func _create_instance(kind: int) -> MultiMeshInstance3D:
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = TreeLayer.create_multimesh(_library.full_mesh(kind))
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Den Schatten wirft das vereinfachte Mesh desselben Baums, mit einem Zehntel der Dreiecke.
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
