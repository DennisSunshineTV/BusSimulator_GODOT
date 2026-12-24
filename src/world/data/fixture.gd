class_name Fixture
extends RefCounted
## Freistehende Gegenstände im öffentlichen Raum. In [WorldData] stehen nur Ort, Drehung und Art.

## Werte werden gespeichert: nur hinten ergänzen.
enum Kind {
	BASKET, POST_BOX, GLASS_BANK, INFO_BOARD, GUIDE_POST, PICNIC_TABLE, CROSS, SHRINE, HIDE,
	MEMORIAL, VENDING, FOUNTAIN, CHARGER, PHONE, PUMP, SILO,
	SLIDE, SWING, SEESAW, SPRINGER, SANDPIT, CLIMBER,
	GOAL, SMALL_GOAL, TENNIS_NET, VOLLEY_NET, FLOODLIGHT, RAMP, SKATE_BOX,
	GRAVE, WIDE_GRAVE, OLD_GRAVE,
}

## Halbe Größe des Hindernisses je Art; was fehlt, hält niemanden auf.
const OBSTACLES: Dictionary[Kind, Vector3] = {
	Kind.BASKET: Vector3(0.2, 0.5, 0.2), Kind.POST_BOX: Vector3(0.22, 0.75, 0.18),
	Kind.GLASS_BANK: Vector3(2.6, 0.8, 0.65), Kind.INFO_BOARD: Vector3(0.95, 1.1, 0.12),
	Kind.GUIDE_POST: Vector3(0.08, 1.25, 0.08), Kind.PICNIC_TABLE: Vector3(0.95, 0.38, 0.8),
	Kind.CROSS: Vector3(0.35, 1.0, 0.28), Kind.SHRINE: Vector3(0.7, 1.2, 0.55),
	Kind.HIDE: Vector3(1.0, 2.2, 1.0), Kind.MEMORIAL: Vector3(0.9, 1.4, 0.6),
	Kind.VENDING: Vector3(0.2, 0.75, 0.15), Kind.FOUNTAIN: Vector3(1.4, 0.4, 1.4),
	Kind.CHARGER: Vector3(0.25, 0.9, 0.2), Kind.PHONE: Vector3(0.15, 0.9, 0.15),
	Kind.PUMP: Vector3(0.9, 1.0, 0.45), Kind.SILO: Vector3(1.7, 4.5, 1.7),
	Kind.SLIDE: Vector3(0.7, 1.4, 1.6), Kind.SWING: Vector3(1.8, 1.1, 0.8),
	Kind.SEESAW: Vector3(1.6, 0.3, 0.2), Kind.CLIMBER: Vector3(1.4, 1.5, 1.4),
	Kind.GOAL: Vector3(3.7, 1.2, 0.8), Kind.SMALL_GOAL: Vector3(2.5, 1.0, 0.5),
	Kind.TENNIS_NET: Vector3(6.4, 0.5, 0.05), Kind.VOLLEY_NET: Vector3(4.8, 1.2, 0.06),
	Kind.FLOODLIGHT: Vector3(0.2, 3.0, 0.2), Kind.RAMP: Vector3(2.4, 0.6, 1.2),
	Kind.SKATE_BOX: Vector3(1.5, 0.25, 0.6), Kind.GRAVE: Vector3(0.45, 0.4, 0.95),
	Kind.WIDE_GRAVE: Vector3(0.95, 0.45, 0.95), Kind.OLD_GRAVE: Vector3(0.45, 0.6, 0.3),
}


## Lage im Raum: z zeigt in Blickrichtung, [param turn] ist deren Winkel in der Ebene.
static func pose(foot: Vector3, turn: float) -> Transform3D:
	var front: Vector2 = Vector2.from_angle(turn)
	var out: Vector3 = Vector3(front.x, 0.0, front.y)
	return Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), foot)
