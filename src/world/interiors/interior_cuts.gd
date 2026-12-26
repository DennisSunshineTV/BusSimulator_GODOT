class_name InteriorCuts
extends RefCounted
## Öffnet Türen und Fenster in der Außenwand des begehbaren Gebäudes.
##
## Nur die Kacheln um dieses Gebäude erhalten Fassungen der Shader mit gesetzter Weiche. Alle
## anderen Kacheln und das Fahren ohne Fußgang bleiben davon unberührt.

## Knoten mit Wänden, Fenstern, Gelände oder Höfen melden sich in dieser Gruppe an.
const GROUP: StringName = &"doorway_hosts"
const _SWITCH: StringName = &"DOORWAYS"
## Nur Shader, die diese Datei einbinden, haben eine Fassung mit Durchbrüchen.
const _INCLUDE: String = "doorways.gdshaderinc"
const _BEHIND: float = 0.4

## Fassungen je Material; ohne Durchbrüche [code]null[/code].
var _variants: Dictionary[Material, ShaderMaterial] = {}
var _values: Dictionary[StringName, Variant] = {}
## Kennungen der Knoten; Kacheln können inzwischen verschwunden sein.
var _changed: PackedInt64Array = []
var _area: AABB


func _variant_of(source: ShaderMaterial) -> ShaderMaterial:
	if source == null:
		return null
	if not _variants.has(source):
		var variant: ShaderMaterial = null
		if source.shader.code.contains(_INCLUDE):
			variant = source.duplicate()
			variant.shader = ShaderVariant.of(source.shader, _SWITCH)
			_apply(variant)
		_variants[source] = variant
	return _variants[source]


func _apply(variant: ShaderMaterial) -> void:
	for key: StringName in _values:
		variant.set_shader_parameter(key, _values[key])


func open(plan: InteriorPlan) -> void:
	close()
	var places: PackedVector4Array = []
	var frames: PackedVector4Array = []
	for gap: InteriorPlan.Gap in plan.gaps:
		var at: Transform3D = plan.frame * RoomShell.frame_of(gap)
		var half_height: float = (gap.high - gap.low) * 0.5
		var low: float = 0.0
		if gap.is_door:
			# Bis unter die Schwelle, sonst bleibt am Boden ein Streifen stehen.
			low = 0.06
		var middle: Vector3 = at.origin + Vector3.UP * (half_height - low)
		places.append(Vector4(middle.x, middle.y, middle.z, gap.width() * 0.5))
		frames.append(Vector4(at.basis.x.x, at.basis.x.z, half_height + low, _BEHIND))
	var ring: PackedVector2Array = []
	for corner: Vector2 in plan.room:
		var place: Vector3 = plan.frame * RoomShell.lift(corner, 0.0)
		ring.append(Vector2(place.x, place.z))
	_area = AABB(plan.frame.origin, Vector3.ZERO)
	for corner: Vector2 in ring:
		_area = _area.expand(Vector3(corner.x, plan.frame.origin.y, corner.y))
	_area = _area.grow(1.0)
	_values = {
		&"doorway_count": places.size(), &"doorway_places": places, &"doorway_frames": frames,
		&"room_corners": ring.size(), &"room_ring": ring,
	}
	for source: Material in _variants:
		if _variants[source] != null:
			_apply(_variants[source])


## Versieht Kacheln, die seit dem letzten Aufruf dazugekommen sind.
func refresh(tree: SceneTree) -> void:
	for host: Node in tree.get_nodes_in_group(GROUP):
		var parts: Array[Node] = host.get_children()
		parts.append(host)
		for part: Node in parts:
			var mesh: MeshInstance3D = part as MeshInstance3D
			if mesh == null or mesh.has_meta(_SWITCH):
				continue
			if not (mesh.global_transform * mesh.get_aabb()).intersects(_area):
				continue
			for index: int in mesh.mesh.get_surface_count():
				var variant: ShaderMaterial = _variant_of(mesh.mesh.surface_get_material(index) as ShaderMaterial)
				if variant != null:
					mesh.set_surface_override_material(index, variant)
					mesh.set_meta(_SWITCH, true)
			if mesh.has_meta(_SWITCH):
				_changed.append(mesh.get_instance_id())


func close() -> void:
	for id: int in _changed:
		var mesh: MeshInstance3D = instance_from_id(id) as MeshInstance3D
		if mesh == null:
			continue
		for index: int in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(index, null)
		mesh.remove_meta(_SWITCH)
	_changed.clear()
