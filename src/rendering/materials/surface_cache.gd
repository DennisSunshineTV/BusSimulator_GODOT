class_name SurfaceCache
extends RefCounted
## Legt berechnete Oberflächen auf der Festplatte ab.
##
## Der Dateiname enthält eine Prüfsumme des Rezepts. Geänderte Rezepte erzeugen
## dadurch von selbst neue Dateien, veraltete werden beim Schreiben entfernt.

const DIRECTORY: String = "user://cache/surfaces"
## Bei Änderungen am Algorithmus von [SurfaceGenerator] erhöhen.
const _GENERATOR_VERSION: int = 1


## Liest die Oberfläche aus dem Cache oder berechnet und speichert sie.
## Für Hintergrundthreads geeignet.
static func load_or_generate(recipe: SurfaceRecipe, directory: String = DIRECTORY) -> SurfaceImages:
	var path: String = path_for(recipe, directory)
	var images: SurfaceImages = _read(path, recipe.resolution)
	if images == null:
		images = SurfaceGenerator.generate(recipe)
		_remove_outdated(recipe, directory)
		_write(path, directory, images)
	return images


static func path_for(recipe: SurfaceRecipe, directory: String = DIRECTORY) -> String:
	var fingerprint: String = "%d|%s" % [_GENERATOR_VERSION, recipe.fingerprint()]
	return directory.path_join("%s-%s.surface" % [recipe.id, fingerprint.md5_text()])


static func _read(path: String, size: int) -> SurfaceImages:
	var file: FileAccess = FileAccess.open_compressed(
		path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD
	)
	if file == null:
		return null
	var bytes_per_image: int = _byte_count(size)
	if file.get_length() != bytes_per_image * 3:
		return null
	var images: SurfaceImages = SurfaceImages.new()
	images.albedo = _read_image(file, size, bytes_per_image)
	images.normal = _read_image(file, size, bytes_per_image)
	images.orm = _read_image(file, size, bytes_per_image)
	return images


static func _read_image(file: FileAccess, size: int, bytes: int) -> Image:
	return Image.create_from_data(size, size, true, Image.FORMAT_RGB8, file.get_buffer(bytes))


static func _write(path: String, directory: String, images: SurfaceImages) -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	# Erst vollständig schreiben, dann umbenennen: Abbrüche hinterlassen keine
	# halbe Cache-Datei. Die Prozessnummer trennt gleichzeitig laufende Instanzen.
	var temporary: String = "%s.%d.tmp" % [path, OS.get_process_id()]
	var file: FileAccess = FileAccess.open_compressed(
		temporary, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD
	)
	if file == null:
		GameLog.warning("Material", "Cache nicht beschreibbar: %s" % directory)
		return
	file.store_buffer(images.albedo.get_data())
	file.store_buffer(images.normal.get_data())
	file.store_buffer(images.orm.get_data())
	file.close()
	if DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)


static func _remove_outdated(recipe: SurfaceRecipe, directory: String) -> void:
	if not DirAccess.dir_exists_absolute(directory):
		return
	for file_name: String in DirAccess.get_files_at(directory):
		if file_name.begins_with(recipe.id + "-") and file_name.ends_with(".surface"):
			DirAccess.remove_absolute(directory.path_join(file_name))


static func _byte_count(size: int) -> int:
	return Image.create_empty(size, size, true, Image.FORMAT_RGB8).get_data_size()
