class_name BackgroundFile
extends RefCounted
## Liest eine Ressource auf einem Nebenthread, während das Bild weiterläuft.


## Mit [code]await[/code] erhält man die Ressource oder [code]null[/code], wenn sie sich nicht lesen
## lässt. [param on_progress] bekommt je Bild den gelesenen Anteil von 0 bis 1.
static func read(
	path: String, type: String, tree: SceneTree, on_progress: Callable = Callable()
) -> Resource:
	# Ohne weitere Nebenthreads für Abhängigkeiten: Dabei lässt Godot 4.8 Ladeobjekte im Speicher zurück.
	if not ResourceLoader.exists(path, type) or ResourceLoader.load_threaded_request(path, type) != OK:
		return null
	var state: Array[float] = []
	while ResourceLoader.load_threaded_get_status(path, state) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if on_progress.is_valid():
			on_progress.call(state[0])
		await tree.process_frame
	return ResourceLoader.load_threaded_get(path)
