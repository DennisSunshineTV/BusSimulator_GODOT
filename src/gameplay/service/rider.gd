class_name Rider
extends RefCounted
## Fahrgast einer Fahrt: wo er ein- und aussteigt und wie er bezahlt.

enum State { WAITING, BOARDING, RIDING, LEAVING, GONE, LEFT_BEHIND }
enum Ticket { PASS, PHONE, CASH }

## Steigt erst hinter der letzten Haltestelle dieser Fahrt aus.
const BEYOND: int = 9999
## Saß schon vor der ersten Haltestelle im Bus.
const ABOARD: int = -1

var from: int
var to: int
var ticket: Ticket = Ticket.PASS
## Bestimmt Aussehen und Gewohnheiten.
var number: int
var state: State = State.WAITING


func is_in_bus() -> bool:
	return state in [State.BOARDING, State.RIDING]
