class_name TileLayer
extends RefCounted
## Eine Inhaltsebene der Welt (Gelände, Straßen, Gebäude …), die kachelweise
## geladen und entladen wird.

## Ladeentfernung in Metern vom Betrachter bis zum Kachelrand.
var radius: float = 500.0
## Ob die Ladeentfernung mit der Qualitätsstufe wächst und schrumpft.
var scales_with_quality: bool = true
## Gröbere Ebene, die ausgeblendet wird, solange diese Kachel geladen ist.
var replaces: TileLayer
## Dringlichkeit gegenüber anderen Ebenen; kleiner lädt früher.
var priority_factor: float = 1.0


## Berechnet die Kachel. Läuft im Hintergrund, darf den Szenenbaum nicht berühren.
## [code]null[/code] bedeutet: Kachel ist leer.
func build(_tile: Vector2i) -> Variant:
	return null


## Erzeugt aus dem Ergebnis von [method build] den Node. Läuft im Hauptthread.
func instantiate(_data: Variant) -> Node3D:
	return null
