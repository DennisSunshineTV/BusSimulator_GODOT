class_name HorizonMesh
extends RefCounted
## Grobes Umland rund um das Spielgebiet.

## Senkt den Übergang ab, damit das feine Gelände den Rand verdeckt.
const _BORDER_DROP: float = 14.0


static func build(world: WorldData, material: Material) -> ArrayMesh:
	var builder: SurfaceBuilder = SurfaceBuilder.new()
	var size: Vector2i = world.horizon_size
	var inner: Rect2 = world.bounds()
	for row: int in size.y:
		for column: int in size.x:
			var at: Vector2 = world.horizon_origin + Vector2(column, row) * world.horizon_step
			var height: float = world.horizon_heights[row * size.x + column]
			if inner.grow(world.horizon_step).has_point(at):
				height -= _BORDER_DROP
			var normal: Vector3 = Vector3(
				_height(world, column - 1, row) - _height(world, column + 1, row),
				world.horizon_step * 2.0,
				_height(world, column, row - 1) - _height(world, column, row + 1)
			).normalized()
			builder.add_vertex(Vector3(at.x, height, at.y), normal, at)
	var skipped: Rect2 = inner.grow(-world.horizon_step * 1.5)
	for row: int in size.y - 1:
		for column: int in size.x - 1:
			var at: Vector2 = world.horizon_origin + Vector2(column, row) * world.horizon_step
			if skipped.has_point(at):
				continue
			var corner: int = row * size.x + column
			builder.add_triangle(corner, corner + 1, corner + size.x + 1)
			builder.add_triangle(corner, corner + size.x + 1, corner + size.x)
	var mesh: ArrayMesh = ArrayMesh.new()
	builder.append_to(mesh, material)
	return mesh


static func _height(world: WorldData, column: int, row: int) -> float:
	var x: int = clampi(column, 0, world.horizon_size.x - 1)
	var y: int = clampi(row, 0, world.horizon_size.y - 1)
	return world.horizon_heights[y * world.horizon_size.x + x]
