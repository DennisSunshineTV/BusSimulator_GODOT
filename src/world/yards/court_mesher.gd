class_name CourtMesher
extends RefCounted
## Dünne Flächen für die Linien von Spielfeldern. Sie folgen dem Boden, court.gdshader malt.

const _STEP: float = 3.0
const _RIM: float = 0.4
const _LIFT: float = 0.012


static func add(
	target: SurfaceBuilder, court: CourtData, index: WorldIndex, origin: Vector3
) -> void:
	var half: Vector2 = court.size * 0.5
	var reach: Vector2 = half + Vector2(_RIM, _RIM)
	var cells: Vector2i = Vector2i((reach * 2.0 / _STEP).ceil())
	var side: Vector2 = court.along.orthogonal()
	var first: int = target.vertices.size()
	for row: int in cells.y + 1:
		for column: int in cells.x + 1:
			var local: Vector2 = (Vector2(column, row) / Vector2(cells) * 2.0 - Vector2.ONE) * reach
			var place: Vector2 = court.center + court.along * local.x + side * local.y
			target.add_vertex(
				Vector3(place.x, index.standing_height(place) + _LIFT, place.y) - origin, Vector3.UP, local
			)
			target.add_custom(Vector4(half.x, half.y, court.kind, 0.0))
	for row: int in cells.y:
		for column: int in cells.x:
			var corner: int = first + row * (cells.x + 1) + column
			var below: int = corner + cells.x + 1
			target.add_triangle(corner, below + 1, corner + 1)
			target.add_triangle(corner, below, below + 1)
