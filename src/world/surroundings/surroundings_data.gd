class_name SurroundingsData
extends Resource
## Umland des Spielgebiets bis zum Horizont, erzeugt von [code]tools/world_import[/code]: fertige
## Meshes aus echten Kartendaten. Befahrbar ist es nicht.

const PATH: String = "res://data/world/surroundings.res"

## Bodenart ([enum WorldTypes.Ground]) und Äcker ([FieldCode]) als Karten.
@export var ground_map: Image
@export var field_map: Image
@export var map_origin: Vector2
@export var map_step: float
## Kantenlänge der Quadrate, aus denen die Schläge bestehen.
@export var field_band: float
## Streifen rings um das Spielgebiet mit einzelnen Bäumen und Häusern, siehe [Outskirts].
@export var outskirts: WorldData
@export var terrain: Array[ArrayMesh] = []
@export var forests: Array[ArrayMesh] = []
@export var roads: Array[ArrayMesh] = []
## Je Ausschnitt ein Puffer mit [constant HOUSE_STRIDE] Werten je Haus, siehe [SurroundingsHouses].
@export var houses: Array[PackedFloat32Array] = []
## In diesem Rechteck sind alle Häuser verzeichnet.
@export var house_area: Rect2
## Köpfe der Straßenlaternen.
@export var lamps: PackedVector3Array

const HOUSE_STRIDE: int = 20
