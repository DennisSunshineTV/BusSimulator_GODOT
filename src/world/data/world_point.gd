class_name WorldPoint
extends Resource
## Einzelobjekt an einer Position.

@export var kind: WorldTypes.PointKind
@export var position: Vector3
## Blickrichtung in der Ebene; Null, wenn unbekannt.
@export var facing: Vector2
@export var text: String = ""
