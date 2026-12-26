class_name RoomCast
extends RefCounted
## Menschen für die begehbaren Räume: Personal in Hausfarbe und wechselnde Kundschaft. Sie
## entstehen im Hintergrund und bleiben für den nächsten Besuch erhalten.

const _STAFF_VARIANTS: int = 6
const _ROOM_TEMPERATURE: float = 21.0

var _customers: PeopleStock = PeopleStock.new(Atmosphere.temperature(), 5)
var _staff: Dictionary[String, PersonModel] = {}
var _ordered: Dictionary[String, bool] = {}


## Der Mensch oder [code]null[/code], solange er noch entsteht.
func customer(number: int) -> PersonModel:
	_customers.order(number)
	return _customers.find(number)


## [param is_casual] trägt die Hausfarbe als Shirt, sonst ein helles Hemd.
func staff(number: int, accent: Color, is_casual: bool) -> PersonModel:
	var variant: int = number % _STAFF_VARIANTS
	var key: String = "%d %s %s" % [variant, accent.to_html(), is_casual]
	if not _ordered.has(key):
		_ordered[key] = true
		Jobs.submit(
			func() -> PersonModel: return PersonModel.of(_dress(variant, accent, is_casual)),
			func(model: PersonModel) -> void:
				model.paint()
				_staff[key] = model
		)
	return _staff.get(key)


static func _dress(variant: int, accent: Color, is_casual: bool) -> PersonShape:
	# Nummern, deren letzte Ziffer kein Telefon in der Hand bedeutet.
	var shape: PersonShape = PersonShape.create(217 + variant * 110 + variant % 3, _ROOM_TEMPERATURE)
	if shape.age in [PersonShape.Age.CHILD, PersonShape.Age.TEEN]:
		shape.age = PersonShape.Age.ADULT
		shape.height = 1.7 + variant * 0.02
	shape.bag = PersonShape.Bag.NONE
	shape.headwear = PersonShape.Headwear.NONE
	shape.has_scarf = false
	shape.has_gloves = false
	shape.pattern = 0
	shape.top = PersonShape.Top.TSHIRT if is_casual else PersonShape.Top.SHIRT
	shape.is_top_open = false
	shape.top_color = accent if is_casual else Color(0.8, 0.82, 0.84)
	shape.inner_color = Color(0.85, 0.86, 0.87)
	shape.bottom = PersonShape.Bottom.TROUSERS
	shape.bottom_color = Color(0.09, 0.09, 0.1)
	return shape
