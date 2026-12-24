class_name SurfaceCache
extends RefCounted
## Legt berechnete Oberflächen auf der Festplatte ab.
##
## Der Dateiname enthält eine Prüfsumme des Rezepts samt Shader. Geänderte Rezepte erzeugen
## dadurch von selbst neue Dateien, veraltete werden beim Schreiben entfernt.

const DIRECTORY: String = "user://cache/surfaces"
## Bei Änderungen am Dateiaufbau oder an der Nachbearbeitung erhöhen.
const _VERSION: int = 5
const _MAGIC: int = 0x46525553


static func path_for(recipe: SurfaceRecipe, directory: String = DIRECTORY) -> String:
	return _path(recipe.id, recipe.fingerprint(), directory)


## Liest eine abgelegte Oberfläche; [code]null[/code], wenn sie fehlt oder beschädigt ist.
static func read(recipe: SurfaceRecipe, directory: String = DIRECTORY) -> SurfaceImages:
	return read_entry(recipe.id, recipe.fingerprint(), directory)


static func write(
	recipe: SurfaceRecipe, images: SurfaceImages, directory: String = DIRECTORY
) -> void:
	write_entry(recipe.id, recipe.fingerprint(), images, directory)


static func _path(id: StringName, fingerprint: String, directory: String) -> String:
	var key: String = "%d|%s" % [_VERSION, fingerprint]
	return directory.path_join("%s-%s.surface" % [id, key.md5_text()])


## Wie [method read] für Bilder ohne Rezept; [param fingerprint] beschreibt ihre Herkunft.
static func read_entry(
	id: StringName, fingerprint: String, directory: String = DIRECTORY
) -> SurfaceImages:
	var file: FileAccess = FileAccess.open_compressed(
		_path(id, fingerprint, directory), FileAccess.READ, FileAccess.COMPRESSION_ZSTD
	)
	if file == null or file.get_32() != _MAGIC:
		return null
	var images: SurfaceImages = SurfaceImages.new()
	images.average = Color(file.get_float(), file.get_float(), file.get_float())
	images.albedo = _read_image(file)
	images.normal = _read_image(file)
	images.orm = _read_image(file)
	return images if images.maps().all(_is_intact) else null


static func write_entry(
	id: StringName, fingerprint: String, images: SurfaceImages, directory: String = DIRECTORY
) -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	_remove_outdated(id, directory)
	# Erst vollständig schreiben, dann umbenennen: Abbrüche hinterlassen keine
	# halbe Cache-Datei. Die Prozessnummer trennt gleichzeitig laufende Instanzen.
	var path: String = _path(id, fingerprint, directory)
	var temporary: String = "%s.%d.tmp" % [path, OS.get_process_id()]
	var file: FileAccess = FileAccess.open_compressed(
		temporary, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD
	)
	if file == null:
		GameLog.warning("Material", "Cache nicht beschreibbar: %s" % directory)
		return
	file.store_32(_MAGIC)
	file.store_float(images.average.r)
	file.store_float(images.average.g)
	file.store_float(images.average.b)
	for image: Image in images.maps():
		var data: PackedByteArray = image.get_data()
		file.store_32(image.get_width())
		file.store_32(image.get_format())
		file.store_32(data.size())
		file.store_buffer(data)
	file.close()
	if DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)


static func _read_image(file: FileAccess) -> Image:
	var size: int = file.get_32()
	var format: Image.Format = file.get_32() as Image.Format
	var bytes: int = file.get_32()
	if size <= 0 or size > 8192 or bytes <= 0 or file.get_position() + bytes > file.get_length():
		return null
	return Image.create_from_data(size, size, true, format, file.get_buffer(bytes))


static func _is_intact(image: Image) -> bool:
	return image != null and not image.is_empty()


static func _remove_outdated(id: StringName, directory: String) -> void:
	for file_name: String in DirAccess.get_files_at(directory):
		if file_name.begins_with(id + "-") and file_name.ends_with(".surface"):
			DirAccess.remove_absolute(directory.path_join(file_name))
