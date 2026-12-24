class_name FieldCode
extends RefCounted
## Verschlüsselung der Ackerparzellen: zwei Byte je Rasterpunkt der Weltdaten.
##
## Das erste Byte ist die Richtung der Reihen, 256 Schritte auf 180 Grad. Das zweite enthält
## die Frucht ([enum CropCalendar.Crop], untere drei Bit) und die Variante; 0 heißt kein Acker.
## Parzellen bestehen aus gedrehten Quadraten von [constant BAND] Metern, gemessen vom
## Weltursprung. Dadurch kennt der Shader ihre Grenzen genauer als das Raster.

const BAND: float = 9.0
const VARIANTS: int = 4
const CROP_BITS: int = 3
const _STEPS: float = 256.0


static func direction_byte(angle: float) -> int:
	return roundi(fposmod(angle, PI) / PI * _STEPS) & 0xFF


## Laufrichtung der Reihen.
static func along(direction: int) -> Vector2:
	return Vector2.from_angle(direction * PI / _STEPS)


static func crop_byte(crop: int, variant: int) -> int:
	return crop | variant << CROP_BITS


static func crop_of(code: int) -> int:
	return code & (1 << CROP_BITS) - 1


static func variant_of(code: int) -> int:
	return code >> CROP_BITS


## Lage im Feldraster: x längs, y quer der Reihen, in Metern.
static func to_frame(place: Vector2, direction: int) -> Vector2:
	var axis: Vector2 = along(direction)
	return Vector2(place.dot(axis), place.dot(axis.orthogonal() * -1.0))
