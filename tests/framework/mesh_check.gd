class_name MeshCheck
extends RefCounted
## Prüft Flächen auf Dreiecke, die ihren Normalen den Rücken zukehren. Solche Flächen sind von
## außen unsichtbar und zeigen dafür ihre Innenseite.


## Anteil der verkehrt gewickelten Dreiecke.
static func flipped_share(surface: SurfaceBuilder) -> float:
	var flipped: int = 0
	for first: int in range(0, surface.indices.size(), 3):
		var a: int = surface.indices[first]
		var b: int = surface.indices[first + 1]
		var c: int = surface.indices[first + 2]
		var facing: Vector3 = (surface.vertices[c] - surface.vertices[a]).cross(
			surface.vertices[b] - surface.vertices[a]
		)
		var normal: Vector3 = surface.normals[a] + surface.normals[b] + surface.normals[c]
		if facing.length_squared() > 1e-14 and facing.normalized().dot(normal.normalized()) < -0.05:
			flipped += 1
	return flipped * 3.0 / maxf(1.0, surface.indices.size())
