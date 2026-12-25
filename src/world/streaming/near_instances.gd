class_name NearInstances
extends Node3D
## Detailreiche Teile einer Kachel (Bäume mit allen Zweigen, Heckenzweige). Nur der Umkreis der
## Kamera wird gezeichnet; die Auswahl rückt in kleinen Schritten mit.

const _STEP: float = 5.0
## Werte je Exemplar: Lage und vier freie Werte.
const _STRIDE: float = 16.0

var _buffers: Dictionary[Vector3i, PackedFloat32Array]
var _parts: int
var _with_colors: bool
var _mesh_of: Callable
var _reach: Callable
var _instances: Dictionary[int, MultiMeshInstance3D] = {}
var _last_eye: Vector2 = Vector2.INF
var _last_reach: float = 0.0


## [param buffers]: Exemplare je Teilstück und Sorte (Spalte, Zeile, Sorte) bei [param parts]
## Teilstücken je Achse. [param mesh_of] liefert das Mesh einer Sorte, [param reach] die
## aktuelle Sichtweite.
func _init(
	buffers: Dictionary[Vector3i, PackedFloat32Array], parts: int, with_colors: bool,
	mesh_of: Callable, reach: Callable
) -> void:
	_buffers = buffers
	_parts = parts
	_with_colors = with_colors
	_mesh_of = mesh_of
	_reach = reach


## [param with_colors]: Die vier freien Werte färben das Exemplar, statt nur im Shader anzukommen.
static func create_multimesh(mesh: Mesh, with_colors: bool = false) -> MultiMesh:
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = with_colors
	instances.use_custom_data = not with_colors
	instances.mesh = mesh
	return instances


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var offset: Vector3 = camera.global_position - global_position
	var eye: Vector2 = Vector2(offset.x, offset.z)
	var reach: float = _reach.call()
	if eye.distance_to(_last_eye) > _STEP or not is_equal_approx(_last_reach, reach):
		_last_eye = eye
		_last_reach = reach
		_select(eye, reach + _STEP)


func _select(eye: Vector2, reach: float) -> void:
	var buffers: Dictionary[int, PackedFloat32Array] = {}
	var size: float = WorldStreamer.TILE_SIZE / _parts
	for key: Vector3i in _buffers:
		var cell: Rect2 = Rect2(Vector2(key.x, key.y) * size, Vector2(size, size))
		if eye.clamp(cell.position, cell.end).distance_to(eye) > reach:
			continue
		var collected: PackedFloat32Array = buffers.get(key.z, PackedFloat32Array())
		collected.append_array(_buffers[key])
		buffers[key.z] = collected
	for kind: int in _instances:
		if not buffers.has(kind):
			_instances[kind].visible = false
	for kind: int in buffers:
		if not _instances.has(kind):
			_instances[kind] = _create_instance(kind)
		var node: MultiMeshInstance3D = _instances[kind]
		var data: PackedFloat32Array = buffers[kind]
		node.multimesh.instance_count = floori(data.size() / _STRIDE)
		node.multimesh.buffer = data
		node.visible = true


func _create_instance(kind: int) -> MultiMeshInstance3D:
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = create_multimesh(_mesh_of.call(kind) as Mesh, _with_colors)
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.layers = RenderLayers.DETAIL
	# Den Schatten wirft die einfachere Fassung desselben Gegenstands.
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
