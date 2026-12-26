class_name Assortment
extends RefCounted
## Sortimente: welche Formen, Größen und Farben die Waren eines Regals haben.

enum Topic {
	GROCERY, CHILLED, FROZEN, DRINKS, SWEETS, BREAD, HOUSEHOLD, COSMETIC, MEDICINE, TEA, BOOKS, ELECTRIC, TOOLS,
	GARDEN, SPIRITS, SHOES, FOLDED, HONEY, CIGARETTES, TOYS, PET, PAINT, SPORT, WARES, GADGETS, BAGS,
}


## Eine Sorte Ware mit ihrer mittleren Größe.
class Item:
	extends RefCounted
	var form: Goods.Form
	var size: Vector3
	var colors: PackedColorArray


const _BRIGHT: PackedColorArray = [
	Color(0.82, 0.16, 0.13), Color(0.93, 0.72, 0.12), Color(0.13, 0.4, 0.7), Color(0.17, 0.5, 0.24),
	Color(0.92, 0.9, 0.86), Color(0.9, 0.45, 0.1), Color(0.5, 0.2, 0.45), Color(0.35, 0.68, 0.8),
	Color(0.75, 0.62, 0.4), Color(0.9, 0.86, 0.6),
]
const _PALE: PackedColorArray = [
	Color(0.93, 0.93, 0.92), Color(0.86, 0.92, 0.95), Color(0.95, 0.88, 0.86), Color(0.88, 0.94, 0.86),
	Color(0.92, 0.9, 0.8), Color(0.75, 0.86, 0.93),
]
const _DRINKS: PackedColorArray = [
	Color(0.35, 0.18, 0.06), Color(0.1, 0.3, 0.13), Color(0.75, 0.86, 0.9), Color(0.85, 0.5, 0.1),
	Color(0.12, 0.07, 0.05), Color(0.8, 0.78, 0.3), Color(0.65, 0.8, 0.85), Color(0.7, 0.12, 0.1),
]
const _CRUST: PackedColorArray = [
	Color(0.62, 0.38, 0.17), Color(0.5, 0.28, 0.12), Color(0.72, 0.5, 0.25), Color(0.4, 0.23, 0.11),
]
const _KRAFT: PackedColorArray = [
	Color(0.66, 0.5, 0.33), Color(0.2, 0.22, 0.2), Color(0.45, 0.13, 0.12), Color(0.8, 0.76, 0.66)
]
const _TOOLS: PackedColorArray = [
	Color(0.85, 0.35, 0.08), Color(0.12, 0.3, 0.5), Color(0.2, 0.2, 0.21),
	Color(0.75, 0.68, 0.12), Color(0.55, 0.56, 0.58),
]
const _FABRIC: PackedColorArray = [
	Color(0.15, 0.18, 0.28), Color(0.6, 0.6, 0.6), Color(0.72, 0.25, 0.27),
	Color(0.86, 0.84, 0.8), Color(0.12, 0.12, 0.13),
	Color(0.4, 0.5, 0.38), Color(0.8, 0.66, 0.45), Color(0.45, 0.6, 0.72), Color(0.76, 0.5, 0.56),
]
const _HONEY: PackedColorArray = [
	Color(0.75, 0.42, 0.06), Color(0.85, 0.6, 0.2), Color(0.5, 0.25, 0.05), Color(0.9, 0.8, 0.5)
]

static var _all: Dictionary[Topic, Array] = {}
static var _mutex: Mutex = Mutex.new()


static func of(topic: Topic) -> Array[Item]:
	_mutex.lock()
	if _all.is_empty():
		_fill()
	_mutex.unlock()
	return _all[topic]


static func _item(form: Goods.Form, width: float, height: float, depth: float, colors: PackedColorArray) -> Item:
	var item: Item = Item.new()
	item.form = form
	item.size = Vector3(width, height, depth)
	item.colors = colors
	return item


static func _fill() -> void:
	var loaf: Goods.Form = Goods.Form.LOAF
	var box: Goods.Form = Goods.Form.BOX
	var bottle: Goods.Form = Goods.Form.BOTTLE
	var can: Goods.Form = Goods.Form.CAN
	var bag: Goods.Form = Goods.Form.BAG
	var book: Goods.Form = Goods.Form.BOOK
	_offer(Topic.GROCERY, [
		_item(box, 0.13, 0.2, 0.06, _BRIGHT), _item(can, 0.085, 0.11, 0.085, _BRIGHT), _item(bag, 0.14, 0.22, 0.07, _BRIGHT),
		_item(can, 0.075, 0.13, 0.075, _HONEY), _item(box, 0.19, 0.28, 0.07, _BRIGHT), _item(
			bottle, 0.07, 0.24, 0.07, _HONEY
		),
	])
	_offer(Topic.CHILLED, [
		_item(can, 0.09, 0.08, 0.09, _PALE), _item(box, 0.09, 0.2, 0.07, _PALE), _item(box, 0.16, 0.05, 0.12, _BRIGHT),
		_item(can, 0.07, 0.1, 0.07, _BRIGHT), _item(bag, 0.15, 0.17, 0.05, _BRIGHT),
	])
	_offer(
		Topic.FROZEN,
		[_item(bag, 0.2, 0.24, 0.09, _BRIGHT), _item(box, 0.26, 0.26, 0.05, _BRIGHT), _item(box, 0.18, 0.12, 0.12, _PALE)]
	)
	_offer(Topic.DRINKS, [
		_item(bottle, 0.09, 0.31, 0.09, _DRINKS), _item(
			bottle, 0.075, 0.25, 0.075, _DRINKS
		), _item(can, 0.065, 0.155, 0.065, _BRIGHT),
		_item(box, 0.09, 0.24, 0.07, _BRIGHT),
	])
	_offer(Topic.SWEETS, [
		_item(box, 0.09, 0.17, 0.03, _BRIGHT), _item(bag, 0.17, 0.24, 0.06, _BRIGHT), _item(box, 0.17, 0.05, 0.1, _BRIGHT),
		_item(bag, 0.2, 0.28, 0.09, _BRIGHT),
	])
	_offer(Topic.BREAD, [
		_item(loaf, 0.3, 0.14, 0.2, _CRUST), _item(loaf, 0.2, 0.13, 0.2, _CRUST), _item(loaf, 0.36, 0.12, 0.15, _CRUST),
	])
	_offer(Topic.HOUSEHOLD, [
		_item(bottle, 0.1, 0.28, 0.09, _BRIGHT), _item(bag, 0.3, 0.3, 0.16, _PALE), _item(box, 0.22, 0.28, 0.12, _BRIGHT),
		_item(can, 0.12, 0.24, 0.12, _PALE), _item(bottle, 0.08, 0.25, 0.07, _PALE),
	])
	_offer(Topic.COSMETIC, [
		_item(bottle, 0.06, 0.19, 0.05, _PALE), _item(can, 0.055, 0.16, 0.055, _BRIGHT), _item(box, 0.06, 0.15, 0.05, _PALE),
		_item(can, 0.08, 0.05, 0.08, _PALE),
	])
	_offer(Topic.MEDICINE, [
		_item(box, 0.11, 0.06, 0.05, _PALE), _item(box, 0.07, 0.13, 0.05, _PALE), _item(bottle, 0.05, 0.13, 0.05, _HONEY),
		_item(can, 0.06, 0.1, 0.06, _PALE),
	])
	_offer(
		Topic.TEA,
		[_item(can, 0.11, 0.17, 0.11, _KRAFT), _item(bag, 0.11, 0.19, 0.06, _KRAFT), _item(can, 0.13, 0.22, 0.13, _KRAFT)]
	)
	_offer(Topic.BOOKS, [
		_item(
			book, 0.035, 0.24, 0.17, _BRIGHT
		), _item(book, 0.05, 0.3, 0.2, _FABRIC), _item(book, 0.21, 0.29, 0.015, _BRIGHT),
		_item(box, 0.12, 0.08, 0.1, _PALE),
	])
	_offer(Topic.ELECTRIC, [
		_item(box, 0.3, 0.26, 0.2, _PALE), _item(box, 0.16, 0.22, 0.1, _BRIGHT), _item(box, 0.4, 0.32, 0.25, _KRAFT),
		_item(box, 0.09, 0.16, 0.06, _BRIGHT),
	])
	_offer(Topic.TOOLS, [
		_item(box, 0.36, 0.2, 0.22, _TOOLS), _item(can, 0.17, 0.2, 0.17, _TOOLS), _item(box, 0.12, 0.22, 0.08, _TOOLS),
		_item(bottle, 0.09, 0.24, 0.09, _TOOLS), _item(box, 0.22, 0.12, 0.18, _KRAFT),
	])
	_offer(Topic.GARDEN, [
		_item(bag, 0.38, 0.4, 0.2, _BRIGHT), _item(can, 0.2, 0.19, 0.2, [Color(0.62, 0.3, 0.17), Color(0.5, 0.25, 0.14)]),
		_item(box, 0.13, 0.24, 0.08, _BRIGHT), _item(bottle, 0.11, 0.3, 0.1, _TOOLS),
	])
	_offer(
		Topic.SPIRITS,
		[
			_item(bottle, 0.08, 0.3, 0.08, _DRINKS), _item(bottle, 0.09, 0.26, 0.07, _HONEY),
			_item(bottle, 0.075, 0.33, 0.075, _DRINKS)
		]
	)
	_offer(Topic.SHOES, [_item(box, 0.31, 0.12, 0.2, _KRAFT), _item(box, 0.33, 0.12, 0.2, _PALE)])
	_offer(Topic.FOLDED, [_item(box, 0.27, 0.05, 0.3, _FABRIC), _item(box, 0.29, 0.09, 0.3, _FABRIC)])
	_offer(
		Topic.HONEY,
		[_item(can, 0.08, 0.1, 0.08, _HONEY), _item(can, 0.07, 0.07, 0.07, _HONEY), _item(can, 0.06, 0.2, 0.06, _PALE)]
	)
	var ball: Goods.Form = Goods.Form.BALL
	_offer(Topic.TOYS, [
		_item(box, 0.36, 0.28, 0.1, _BRIGHT), _item(box, 0.24, 0.32, 0.08, _BRIGHT), _item(box, 0.44, 0.2, 0.16, _BRIGHT),
		_item(ball, 0.22, 0.22, 0.22, _BRIGHT), _item(loaf, 0.2, 0.26, 0.18, _KRAFT),
	])
	_offer(Topic.PET, [
		_item(bag, 0.36, 0.42, 0.16, _BRIGHT), _item(can, 0.085, 0.09, 0.085, _BRIGHT), _item(bag, 0.2, 0.28, 0.1, _KRAFT),
		_item(loaf, 0.44, 0.16, 0.34, _FABRIC), _item(box, 0.14, 0.2, 0.08, _BRIGHT),
	])
	_offer(Topic.PAINT, [
		_item(can, 0.2, 0.22, 0.2, _PALE), _item(can, 0.11, 0.13, 0.11, _BRIGHT), _item(can, 0.28, 0.3, 0.28, _PALE),
		_item(box, 0.2, 0.26, 0.09, _TOOLS), _item(bottle, 0.07, 0.22, 0.07, _BRIGHT),
	])
	_offer(Topic.SPORT, [
		_item(ball, 0.22, 0.22, 0.22, _BRIGHT), _item(loaf, 0.24, 0.17, 0.3, _BRIGHT), _item(box, 0.2, 0.26, 0.1, _TOOLS),
		_item(bottle, 0.075, 0.24, 0.075, _BRIGHT), _item(box, 0.32, 0.12, 0.2, _KRAFT),
	])
	_offer(Topic.WARES, [
		_item(can, 0.24, 0.14, 0.24, _TOOLS), _item(can, 0.09, 0.11, 0.09, _PALE), _item(box, 0.3, 0.24, 0.3, _PALE),
		_item(box, 0.24, 0.18, 0.2, _BRIGHT), _item(bottle, 0.12, 0.3, 0.12, _FABRIC),
	])
	_offer(Topic.GADGETS, [
		_item(box, 0.09, 0.17, 0.04, _PALE), _item(box, 0.16, 0.08, 0.1, _FABRIC), _item(box, 0.1, 0.1, 0.1, _PALE),
	])
	_offer(Topic.BAGS, [
		_item(bag, 0.34, 0.3, 0.16, _FABRIC), _item(bag, 0.24, 0.2, 0.12, _KRAFT), _item(loaf, 0.42, 0.26, 0.2, _FABRIC),
	])
	_offer(Topic.CIGARETTES, [_item(box, 0.055, 0.088, 0.025, _BRIGHT), _item(box, 0.055, 0.088, 0.025, _PALE)])


static func _offer(topic: Topic, items: Array[Item]) -> void:
	_all[topic] = items


static func fabric() -> PackedColorArray:
	return _FABRIC


static func bright() -> PackedColorArray:
	return _BRIGHT


static func crust() -> PackedColorArray:
	return _CRUST
