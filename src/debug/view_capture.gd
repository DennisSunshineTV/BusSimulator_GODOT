class_name ViewCapture
extends Node
## Nimmt feste Prüfansichten des Render-Prüfstands auf, um Bildqualität
## vor und nach einer Änderung zu vergleichen.
##
## Aufruf: [code]godot --path . -- --capture-views --quality=high[/code]

## Bilder, bis zeitlich gefilterte Effekte (SDFGI, Nebel) eingeschwungen sind.
const _SETTLE_FRAMES: int = 90


func run(stage: LookdevStage) -> bool:
	var succeeded: bool = true
	var quality_name: String = Graphics.Quality.find_key(Graphics.quality)
	for view: LookdevView in LookdevStage.create_views():
		stage.show_view(view)
		for _frame: int in _SETTLE_FRAMES:
			await get_tree().process_frame
		var file_name: String = "%s_%s" % [quality_name.to_lower(), view.id]
		if (await Screenshot.capture(get_viewport(), file_name)).is_empty():
			succeeded = false
	return succeeded
