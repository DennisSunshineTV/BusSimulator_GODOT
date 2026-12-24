class_name LinearFeature
extends Resource
## Linienförmiges Objekt: Bach, Zaun, Mauer, Hecke oder Freileitung.

@export var kind: WorldTypes.LineKind
@export var points: PackedVector3Array
@export var width: float = 0.0
## Ob ein Bach aus einem Rohr kommt oder in einem verschwindet.
@export var is_piped_before: bool = false
@export var is_piped_after: bool = false
