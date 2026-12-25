class_name MapData
extends Resource
## Karte der Spielwelt für Hauptmenü und Fahranzeige, erzeugt von [code]tools/world_import[/code].
## Koordinaten sind Weltmeter: x nach Osten, y nach Süden.

const PATH: String = "res://data/world/map.res"

## Arten der Linien in [member lines]; die ersten zehn sind [enum WorldTypes.RoadClass].
const KIND_STREAM: int = 10
const KIND_WALL: int = 11

## Spielwelt und ein breiter Streifen ringsum.
@export var bounds: Rect2
## Bodenart ([enum WorldTypes.Ground]) je Bildpunkt.
@export var ground: Image
@export var lines: ArrayMesh
@export var buildings: ArrayMesh
## Umrisse der Gebäude; sie glätten deren Ränder.
@export var walls: ArrayMesh
## Ortsnamen und ihre Mitte.
@export var place_names: PackedStringArray
@export var place_centers: PackedVector2Array

static var _shared: MapData

var _ground_texture: ImageTexture


static func shared() -> MapData:
	if _shared == null:
		_shared = load(PATH)
	return _shared


func ground_texture() -> ImageTexture:
	if _ground_texture == null:
		_ground_texture = ImageTexture.create_from_image(ground)
	return _ground_texture
