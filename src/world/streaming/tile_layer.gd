class_name TileLayer
extends RefCounted
## Eine Inhaltsebene der Welt (Gelände, Straßen, Gebäude …), die stückweise geladen und entladen
## wird. Ein Stück ist meist eine Kachel; ferne Ebenen fassen mehrere zusammen.

## Ladeentfernung in Metern vom Betrachter bis zum Rand eines Stücks.
var radius: float = 500.0
## Ob die Ladeentfernung mit der Qualitätsstufe wächst und schrumpft.
var scales_with_quality: bool = true
## Gröbere Ebene, die ausgeblendet wird, solange dieses Stück geladen ist.
var replaces: TileLayer
## Dringlichkeit gegenüber anderen Ebenen; kleiner lädt früher.
var priority_factor: float = 1.0
## Kacheln je Achse in einem Stück.
var span: int = 1


## Stück, zu dem eine Kachel gehört.
func piece_of(tile: Vector2i) -> Vector2i:
	return Vector2i((Vector2(tile) / span).floor())


## Nummer einer Kachel in ihrem Stück, gezählt wie in [method tiles_of].
func place_of(tile: Vector2i) -> int:
	var place: Vector2i = tile - piece_of(tile) * span
	return place.y * span + place.x


func rect_of(piece: Vector2i) -> Rect2:
	var size: float = WorldStreamer.TILE_SIZE * span
	return Rect2(Vector2(piece) * size, Vector2.ONE * size)


## Alle Kacheln eines Stücks, Zeile für Zeile.
func tiles_of(piece: Vector2i) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for number: int in span * span:
		tiles.append(piece * span + Vector2i(number % span, floori(number / float(span))))
	return tiles


## Berechnet das Stück. Läuft im Hintergrund, darf den Szenenbaum nicht berühren.
## [code]null[/code] bedeutet: Hier ist nichts.
func build(_piece: Vector2i) -> Variant:
	return null


## Ergänzt die Oberflächen einer Kachel in Koordinaten ab [param _origin], für [MergedLayer].
func extend(
	_surfaces: Dictionary[ShaderMaterial, SurfaceBuilder], _tile: Vector2i, _origin: Vector2
) -> void:
	pass


## Erzeugt aus dem Ergebnis von [method build] den Node. Läuft im Hauptthread.
func instantiate(_data: Variant) -> Node3D:
	return null


## Ob ein Stück fertig dasteht. Manche ergänzen nach dem Einhängen noch Teile.
func is_settled(_node: Node3D) -> bool:
	return true


## Blendet aus, was eine feinere Ebene ersetzt. In [param covered] steht Bit n für die n-te Kachel
## des Stücks, gezählt wie in [method tiles_of].
func cover(node: Node3D, covered: int) -> void:
	node.visible = covered == 0
