class_name PartCorners
extends RefCounted
## Übersetzt Dreiecke in das Format der Textur eines [PartAtlas]; Gegenstück im Shader ist
## parts.gdshaderinc.

## Werte je Eckpunkt: Ort, Normale, UV, zwei freie Werte, Farbe.
const VALUES: int = 12
## Stufen je Achse einer gepackten Richtung; gerade, damit die Null genau getroffen wird.
const _STEPS: float = 4094.0
const _SHIFT: float = 4096.0


## Aufgefüllt auf ganze Splitter zu [param splinter] Ecken. Mit [param with_tangents] stehen in
## den freien Werten Tangente und [param layer] plus eins, dessen Vorzeichen die Händigkeit
## angibt; sonst die ersten beiden Werte von [member SurfaceBuilder.custom].
static func encode(
	surface: SurfaceBuilder, splinter: int, with_tangents: bool = false, layer: int = 0
) -> PackedFloat32Array:
	var corners: int = surface.indices.size()
	var result: PackedFloat32Array = []
	result.resize(ceili(corners / float(splinter)) * splinter * VALUES)
	var directions: PackedFloat32Array = []
	directions.resize(surface.normals.size())
	for index: int in directions.size():
		directions[index] = pack(surface.normals[index])
	var extra: PackedVector2Array = _extra_values(surface, with_tangents, layer)
	for corner: int in corners:
		var vertex: int = surface.indices[corner]
		var at: int = corner * VALUES
		var place: Vector3 = surface.vertices[vertex]
		var uv: Vector2 = surface.uvs[vertex]
		var free: Vector2 = extra[vertex]
		var color: Color = surface.colors[vertex]
		result[at] = place.x
		result[at + 1] = place.y
		result[at + 2] = place.z
		result[at + 3] = directions[vertex]
		result[at + 4] = uv.x
		result[at + 5] = uv.y
		result[at + 6] = free.x
		result[at + 7] = free.y
		result[at + 8] = color.r
		result[at + 9] = color.g
		result[at + 10] = color.b
		result[at + 11] = color.a
	return result


static func _extra_values(
	surface: SurfaceBuilder, with_tangents: bool, layer: int
) -> PackedVector2Array:
	var result: PackedVector2Array = []
	result.resize(surface.vertices.size())
	if with_tangents:
		var tangents: PackedFloat32Array = surface.tangents()
		for vertex: int in result.size():
			var at: int = vertex * 4
			result[vertex] = Vector2(
				pack(Vector3(tangents[at], tangents[at + 1], tangents[at + 2])),
				(layer + 1.0) * (-1.0 if tangents[at + 3] < 0.0 else 1.0)
			)
	elif not surface.custom.is_empty():
		for vertex: int in result.size():
			result[vertex] = Vector2(surface.custom[vertex * 4], surface.custom[vertex * 4 + 1])
	return result


## Richtung als ganze Zahl bis 2^24, genau darstellbar in einem Fließkommawert (Oktaeder).
static func pack(direction: Vector3) -> float:
	var length: float = absf(direction.x) + absf(direction.y) + absf(direction.z)
	if length < 0.000001:
		return pack(Vector3.UP)
	var flat: Vector2 = Vector2(direction.x, direction.y) / length
	if direction.z < 0.0:
		flat = Vector2(
			(1.0 - absf(flat.y)) * (1.0 if flat.x >= 0.0 else -1.0),
			(1.0 - absf(flat.x)) * (1.0 if flat.y >= 0.0 else -1.0)
		)
	flat = ((flat * 0.5 + Vector2(0.5, 0.5)) * _STEPS).round()
	return flat.x + flat.y * _SHIFT


## Wie unpack_direction() im Shader.
static func unpack(code: float) -> Vector3:
	var flat: Vector2 = Vector2(fmod(code, _SHIFT), floorf(code / _SHIFT)) / _STEPS * 2.0 - Vector2.ONE
	var direction: Vector3 = Vector3(flat.x, flat.y, 1.0 - absf(flat.x) - absf(flat.y))
	var fold: float = maxf(-direction.z, 0.0)
	direction.x += -fold if direction.x >= 0.0 else fold
	direction.y += -fold if direction.y >= 0.0 else fold
	return direction.normalized()
