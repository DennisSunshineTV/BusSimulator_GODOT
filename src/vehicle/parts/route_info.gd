class_name RouteInfo
extends RefCounted
## Was Bordrechner und Fahrgastbildschirm über die laufende Fahrt wissen.

## So viele Haltestellen passen auf die Bildschirme.
const SHOWN: int = 4

## Kommende Haltestellen, die nächste zuerst, und ihre planmäßigen Abfahrten.
var stops: PackedStringArray = []
var times: PackedStringArray = []
## Verspätung in Minuten.
var delay: float = 0.0
var delay_text: String = ""
## Ob der Bus an der ersten genannten Haltestelle steht.
var is_at_stop: bool = false
