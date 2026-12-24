class_name PeopleStock
extends RefCounted
## Baut Menschen nach Bedarf im Hintergrund und hebt sie für spätere Fahrten auf.

## So viele verschiedene Menschen gibt es; danach kommen Bekannte wieder.
const VARIANTS: int = 72

var _temperature: float
var _seed: int
var _models: Dictionary[int, PersonModel] = {}
var _ordered: Dictionary[int, bool] = {}


func _init(temperature: float, p_seed: int) -> void:
	_temperature = temperature
	_seed = p_seed


## Der Mensch zu einer Nummer oder [code]null[/code], solange er noch entsteht.
func find(number: int) -> PersonModel:
	return _models.get(number % VARIANTS)


## Bestellt einen Menschen. Kleinere [param priority] kommt zuerst an die Reihe.
func order(number: int, priority: float = 0.0) -> void:
	var variant: int = number % VARIANTS
	if _ordered.has(variant):
		return
	_ordered[variant] = true
	Jobs.submit(
		PersonModel.build.bind(_seed * VARIANTS + variant, _temperature),
		func(model: PersonModel) -> void:
			model.paint()
			_models[variant] = model,
		priority
	)
