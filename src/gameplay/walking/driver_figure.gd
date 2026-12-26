class_name DriverFigure
extends RefCounted
## Der Busfahrer als sichtbarer Mensch in Dienstkleidung.

const _NUMBER: int = 17
const _NAVY: Color = Color(0.075, 0.1, 0.17)
const _LIGHT_BLUE: Color = Color(0.62, 0.72, 0.84)


static func shape(temperature: float) -> PersonShape:
	const MILD: float = 16.0
	const COLD: float = 6.0
	var result: PersonShape = PersonShape.create(_NUMBER, MILD)
	result.age = PersonShape.Age.ADULT
	result.height = WalkerBody.HEIGHT
	result.build = 0.15
	result.bag = PersonShape.Bag.NONE
	result.headwear = PersonShape.Headwear.NONE
	result.hair_color = Color(0.2, 0.13, 0.08)
	result.has_scarf = false
	result.has_gloves = false
	result.has_trainers = false
	result.has_tights = false
	result.pattern = 0
	result.top = PersonShape.Top.JACKET if temperature < MILD else PersonShape.Top.SHIRT
	result.is_top_open = temperature > COLD and temperature < MILD
	result.is_quilted = false
	result.top_color = _NAVY if temperature < MILD else _LIGHT_BLUE
	result.inner_color = _LIGHT_BLUE
	result.bottom = PersonShape.Bottom.TROUSERS
	result.bottom_color = _NAVY * 0.8
	result.shoe_color = Color(0.05, 0.05, 0.055)
	return result


## Rechnet im Hintergrund; [param done] erhält den fertigen Menschen im Hauptthread.
static func order(done: Callable) -> void:
	Jobs.submit(
		func() -> PersonModel: return PersonModel.of(shape(Atmosphere.temperature())),
		func(model: PersonModel) -> void:
			model.paint()
			done.call(model)
	)
