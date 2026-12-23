class_name Screenshot
extends RefCounted
## Speichert das aktuelle Bild als PNG.

const DIRECTORY: String = "user://screenshots"


## Gibt den Dateipfad zurück oder bei Misserfolg einen leeren Text.
static func capture(viewport: Viewport, file_name: String = "") -> String:
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	if image == null or DirAccess.make_dir_recursive_absolute(DIRECTORY) != OK:
		GameLog.error("Bild", "Bildschirmfoto nicht möglich.")
		return ""
	if file_name.is_empty():
		file_name = Time.get_datetime_string_from_system().replace(":", "-")
	var path: String = DIRECTORY.path_join(file_name + ".png")
	var result: Error = image.save_png(path)
	if result != OK:
		GameLog.error("Bild", "Speichern fehlgeschlagen: %s" % error_string(result))
		return ""
	GameLog.info("Bild", ProjectSettings.globalize_path(path))
	return path
