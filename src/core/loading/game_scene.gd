class_name GameScene
extends Node3D
## Basisklasse aller Hauptszenen, die über [code]SceneLoader[/code] geladen werden.
##
## [method prepare] läuft hinter dem Ladebildschirm. Hier erzeugt eine Szene ihre
## prozeduralen Inhalte; erst danach wird sie angezeigt.


func prepare(_progress: LoadProgress) -> void:
	await get_tree().process_frame


## Feste Ansichten für [ViewCapture].
func test_views() -> Array[TestView]:
	return []


## Stellt Kamera und Sonne ein und wartet, bis alles Sichtbare geladen ist.
func show_view(_view: TestView) -> void:
	await get_tree().process_frame


## Setzt die Kamera auf ihre Position der Messfahrt nach so vielen Sekunden.
func place_benchmark_camera(_seconds: float) -> void:
	pass
