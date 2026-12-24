class_name RoofPiece
extends RefCounted
## Ebenes Stück Dachhaut: Höhe über der Traufe = gradient · Punkt + offset.

var polygon: PackedVector2Array
var gradient: Vector2
var offset: float
## Richtung und Lage des Firsts; Kanten darauf erhalten keine Stirnseite.
var ridge_normal: Vector2
var ridge_offset: float
var has_ridge: bool = false


## Fläche, die an der Stelle [param at] die Höhe [param height] hat.
static func create(
	outline: PackedVector2Array, slope: Vector2, at: Vector2, height: float, p_has_ridge: bool
) -> RoofPiece:
	var piece: RoofPiece = RoofPiece.new()
	piece.polygon = outline
	piece.gradient = slope
	piece.offset = height - slope.dot(at)
	piece.has_ridge = p_has_ridge
	piece.ridge_normal = slope.normalized()
	piece.ridge_offset = piece.ridge_normal.dot(at)
	return piece


## Gleiche Ebene mit anderem Umriss.
func with_outline(outline: PackedVector2Array) -> RoofPiece:
	var piece: RoofPiece = RoofPiece.new()
	piece.polygon = outline
	piece.gradient = gradient
	piece.offset = offset
	piece.has_ridge = has_ridge
	piece.ridge_normal = ridge_normal
	piece.ridge_offset = ridge_offset
	return piece


func height_at(point: Vector2) -> float:
	return gradient.dot(point) + offset


func is_on_ridge(point: Vector2) -> bool:
	return has_ridge and absf(ridge_normal.dot(point) - ridge_offset) < 0.02
