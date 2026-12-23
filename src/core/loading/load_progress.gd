class_name LoadProgress
extends RefCounted
## Fortschrittsmeldung zwischen einer ladenden Szene und dem Ladebildschirm.

signal updated(fraction: float, text: String)

var fraction: float = 0.0
var text: String = ""


## Meldet den Fortschritt (0–1). Der Balken läuft dabei nie rückwärts.
func report(p_fraction: float, p_text: String) -> void:
	fraction = maxf(fraction, clampf(p_fraction, 0.0, 1.0))
	text = p_text
	updated.emit(fraction, text)
