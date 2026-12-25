class_name Speech
extends RefCounted
## Sprachausgabe mit den Stimmen des Betriebssystems.

## Bevorzugte Stimme; sonst spricht die erste deutsche.
const _FAVORITE: String = "Katja"
const _RATE: float = 0.95

static var _voice: String = ""
static var _has_searched: bool = false


## Kennung der deutschen Stimme oder leer, wenn keine installiert ist.
static func voice() -> String:
	if not _has_searched:
		_has_searched = true
		_voice = choose(DisplayServer.tts_get_voices())
	return _voice


static func choose(voices: Array[Dictionary]) -> String:
	var result: String = ""
	for candidate: Dictionary in voices:
		var language: String = candidate["language"]
		if not language.to_lower().begins_with("de"):
			continue
		var name: String = candidate["name"]
		if result.is_empty() or name.contains(_FAVORITE):
			result = candidate["id"]
	return result


## Spricht [param text]; Tests und Messungen bleiben stumm.
static func say(text: String, level: float) -> void:
	var volume: int = roundi(clampf(level, 0.0, 1.0) * 100.0)
	if volume > 0 and not LaunchOptions.current().is_automated() and not voice().is_empty():
		DisplayServer.tts_speak(text, voice(), volume, 1.0, _RATE)


static func pause(is_paused: bool) -> void:
	if not _is_speaking():
		return
	if is_paused:
		DisplayServer.tts_pause()
	else:
		DisplayServer.tts_resume()


static func stop() -> void:
	if _is_speaking():
		DisplayServer.tts_stop()


static func _is_speaking() -> bool:
	return _has_searched and not _voice.is_empty() and (DisplayServer.tts_is_speaking() or DisplayServer.tts_is_paused())
