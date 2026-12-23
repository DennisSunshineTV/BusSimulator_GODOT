class_name GameScene
extends Node3D
## Basisklasse aller Hauptszenen, die über [code]SceneLoader[/code] geladen werden.
##
## [method prepare] läuft hinter dem Ladebildschirm. Hier erzeugt eine Szene ihre
## prozeduralen Inhalte; erst danach wird sie angezeigt.


func prepare(_progress: LoadProgress) -> void:
	await get_tree().process_frame
