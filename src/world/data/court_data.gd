class_name CourtData
extends Resource
## Spielfeld mit aufgemalten Linien. Es liegt auf Rasen oder auf einem befestigten Hof.

## Werte werden gespeichert und entsprechen den Zweigen in court.gdshader: nur hinten ergänzen.
enum Kind { SOCCER, TENNIS, VOLLEY }

## Übliche Länge und Breite je Art.
const SIZES: Dictionary[Kind, Vector2] = {
	Kind.SOCCER: Vector2(105.0, 68.0), Kind.TENNIS: Vector2(23.77, 10.97),
	Kind.VOLLEY: Vector2(18.0, 9.0),
}

@export var kind: Kind
@export var center: Vector2
## Längsrichtung.
@export var along: Vector2
## Länge und Breite zwischen den Außenlinien.
@export var size: Vector2
