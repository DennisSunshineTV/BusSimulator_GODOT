class_name BusControls
extends RefCounted
## Bedienwünsche des Fahrers. Die Quelle (Tastatur, Gamepad, Test) ist dem Bus egal.

## Fahrpedal und Bremspedal, 0 bis 1.
var throttle: float = 0.0
var brake: float = 0.0
## Lenkwunsch, -1 (links) bis 1 (rechts).
var steering: float = 0.0
var parking_brake: bool = true
## Haltestellenbremse von Hand; bei offenen Türen greift sie von selbst.
var stop_brake: bool = false
var horn: bool = false
