class_name CropCalendar
extends RefCounted
## Wachstum der Feldfrüchte im Jahreslauf: von der Saat über Blüte und Reife bis zur Stoppel.

## Höchstens sieben Früchte, siehe [constant FieldCode.CROP_BITS].
enum Crop { NONE, WHEAT, BARLEY, RAPESEED, MAIZE, BEET, POTATO, CLOVER }

const NAMES: PackedStringArray = [
	"", "Weizen", "Gerste", "Raps", "Mais", "Zuckerrüben", "Kartoffeln", "Kleegras"
]
## Saat und Ernte benachbarter Felder liegen so viele Tage auseinander.
const _VARIANT_SHIFT: float = 7.0
## Abstand der Reihen in Metern.
const _ROWS: Dictionary[Crop, float] = {
	Crop.WHEAT: 0.15, Crop.BARLEY: 0.15, Crop.RAPESEED: 0.3, Crop.MAIZE: 0.75, Crop.BEET: 0.45,
	Crop.POTATO: 0.75, Crop.CLOVER: 0.15,
}
const _SOIL: WorldTypes.Ground = WorldTypes.Ground.FIELD_SOIL
const _STUBBLE: WorldTypes.Ground = WorldTypes.Ground.FIELD_STUBBLE
const _STRAW: Color = Color(0.72, 0.6, 0.38)


## Aussehen einer Frucht an einem Tag.
class Stage:
	extends RefCounted
	var day: float
	## Wuchshöhe in Metern.
	var height: float
	## Anteil des Bodens, den die Pflanzen von oben verdecken.
	var cover: float
	## Farbe des Bestands von oben.
	var color: Color
	var plant: HerbPlan.Kind
	## Boden darunter: bearbeitet oder Stoppel.
	var soil: WorldTypes.Ground
	## Sichtbarkeit der Fahrgassen.
	var tracks: float
	## Reihenabstand in Metern.
	var row: float


static var _stages: Dictionary[Crop, Array] = {}


## Zustand am Tag [param day]; [param variant] verschiebt den Kalender um einige Tage.
static func stage(crop: Crop, day: float, variant: int = 0) -> Stage:
	var list: Array = _stages[crop]
	var shift: float = (variant - (FieldCode.VARIANTS - 1) * 0.5) * _VARIANT_SHIFT
	var date: float = fposmod(day + shift, Season.DAYS_PER_YEAR)
	var before: Stage = list[-1]
	var after: Stage = list[0]
	for entry: Stage in list:
		if entry.day <= date:
			before = entry
		else:
			after = entry
			break
	var span: float = fposmod(after.day - before.day, Season.DAYS_PER_YEAR)
	var share: float = fposmod(date - before.day, Season.DAYS_PER_YEAR) / maxf(span, 0.001)
	return _blend(before, after, clampf(share, 0.0, 1.0))


## Zwischen Ernte und Vortag springt das Bild, sonst wächst alles stetig.
static func _blend(before: Stage, after: Stage, share: float) -> Stage:
	var result: Stage = Stage.new()
	result.height = lerpf(before.height, after.height, share)
	result.cover = lerpf(before.cover, after.cover, share)
	result.color = before.color.lerp(after.color, share)
	result.tracks = lerpf(before.tracks, after.tracks, share)
	result.plant = before.plant if share < 0.5 else after.plant
	result.soil = before.soil
	result.row = before.row
	return result


static func _add(
	crop: Crop, day: float, height: float, cover: float, color: Color, plant: HerbPlan.Kind,
	tracks: float = 0.0, soil: WorldTypes.Ground = _SOIL
) -> void:
	var entry: Stage = Stage.new()
	entry.day = day
	entry.height = height
	entry.cover = cover
	entry.color = color
	entry.plant = plant
	entry.tracks = tracks
	entry.soil = soil
	entry.row = _ROWS[crop]
	if not _stages.has(crop):
		_stages[crop] = []
	_stages[crop].append(entry)


## Ernte am Tag [param day], danach Stoppel bis zur Bodenbearbeitung.
static func _harvest(crop: Crop, day: float, ploughed: float, height: float = 0.11) -> void:
	_add(crop, day, height, 0.0, _STRAW, HerbPlan.Kind.LAWN, 0.35, _STUBBLE)
	_add(crop, ploughed - 0.5, height * 0.8, 0.0, _STRAW.darkened(0.15), HerbPlan.Kind.LAWN, 0.2, _STUBBLE)
	_add(crop, ploughed, 0.0, 0.0, _STRAW, HerbPlan.Kind.LAWN)


static func _static_init() -> void:
	_plan_cereals()
	_plan_rapeseed()
	_plan_row_crops()
	_plan_clover()


static func _plan_cereals() -> void:
	const SPROUT: HerbPlan.Kind = HerbPlan.Kind.SPROUT
	const WHEAT: HerbPlan.Kind = HerbPlan.Kind.WHEAT
	const BARLEY: HerbPlan.Kind = HerbPlan.Kind.BARLEY
	_add(Crop.WHEAT, 0, 0.07, 0.4, Color(0.33, 0.36, 0.20), SPROUT, 0.2)
	_add(Crop.WHEAT, 80, 0.1, 0.6, Color(0.33, 0.39, 0.18), SPROUT, 0.6)
	_add(Crop.WHEAT, 105, 0.24, 0.95, Color(0.28, 0.37, 0.16), SPROUT, 1.0)
	_add(Crop.WHEAT, 122, 0.4, 1.0, Color(0.26, 0.35, 0.16), SPROUT, 1.0)
	_add(Crop.WHEAT, 148, 0.75, 1.0, Color(0.34, 0.40, 0.20), WHEAT, 1.0)
	_add(Crop.WHEAT, 172, 0.86, 1.0, Color(0.5, 0.49, 0.27), WHEAT, 1.0)
	_add(Crop.WHEAT, 188, 0.86, 1.0, Color(0.63, 0.54, 0.3), WHEAT, 1.0)
	_add(Crop.WHEAT, 208, 0.82, 1.0, Color(0.7, 0.57, 0.35), WHEAT, 1.0)
	_harvest(Crop.WHEAT, 208.5, 246)
	_add(Crop.WHEAT, 284, 0.0, 0.0, Color(0.34, 0.41, 0.18), SPROUT)
	_add(Crop.WHEAT, 300, 0.05, 0.2, Color(0.34, 0.41, 0.18), SPROUT)

	_add(Crop.BARLEY, 0, 0.08, 0.45, Color(0.34, 0.37, 0.19), SPROUT, 0.2)
	_add(Crop.BARLEY, 80, 0.14, 0.7, Color(0.33, 0.40, 0.18), SPROUT, 0.6)
	_add(Crop.BARLEY, 105, 0.32, 1.0, Color(0.30, 0.39, 0.16), SPROUT, 1.0)
	_add(Crop.BARLEY, 120, 0.6, 1.0, Color(0.36, 0.43, 0.20), SPROUT, 1.0)
	_add(Crop.BARLEY, 138, 0.86, 1.0, Color(0.45, 0.47, 0.27), BARLEY, 1.0)
	_add(Crop.BARLEY, 162, 0.82, 1.0, Color(0.62, 0.56, 0.33), BARLEY, 1.0)
	_add(Crop.BARLEY, 185, 0.76, 1.0, Color(0.74, 0.62, 0.4), BARLEY, 1.0)
	_harvest(Crop.BARLEY, 185.5, 222)
	# Nach der Gerste wächst Senf als Zwischenfrucht.
	const MUSTARD: HerbPlan.Kind = HerbPlan.Kind.RAPESEED
	_add(Crop.BARLEY, 236, 0.05, 0.2, Color(0.33, 0.41, 0.17), SPROUT)
	_add(Crop.BARLEY, 262, 0.45, 1.0, Color(0.31, 0.39, 0.16), HerbPlan.Kind.PODS)
	_add(Crop.BARLEY, 285, 0.85, 1.0, Color(0.6, 0.56, 0.12), MUSTARD)
	_add(Crop.BARLEY, 310, 0.8, 0.95, Color(0.47, 0.46, 0.17), MUSTARD)
	_add(Crop.BARLEY, 330, 0.3, 0.7, Color(0.33, 0.29, 0.17), HerbPlan.Kind.PODS)
	_add(Crop.BARLEY, 340, 0.05, 0.15, Color(0.31, 0.31, 0.17), SPROUT)


static func _plan_rapeseed() -> void:
	const BLOOM: HerbPlan.Kind = HerbPlan.Kind.RAPESEED
	const PODS: HerbPlan.Kind = HerbPlan.Kind.PODS
	const LEAVES: HerbPlan.Kind = HerbPlan.Kind.BEET
	_add(Crop.RAPESEED, 0, 0.12, 0.6, Color(0.29, 0.33, 0.22), LEAVES, 0.2)
	_add(Crop.RAPESEED, 82, 0.2, 0.9, Color(0.29, 0.36, 0.19), LEAVES, 0.6)
	_add(Crop.RAPESEED, 98, 0.75, 1.0, Color(0.36, 0.42, 0.19), PODS, 1.0)
	_add(Crop.RAPESEED, 109, 1.1, 1.0, Color(0.78, 0.68, 0.1), BLOOM, 1.0)
	_add(Crop.RAPESEED, 122, 1.3, 1.0, Color(0.86, 0.74, 0.07), BLOOM, 1.0)
	_add(Crop.RAPESEED, 134, 1.4, 1.0, Color(0.72, 0.66, 0.13), BLOOM, 1.0)
	_add(Crop.RAPESEED, 146, 1.4, 1.0, Color(0.39, 0.43, 0.20), PODS, 1.0)
	_add(Crop.RAPESEED, 180, 1.4, 1.0, Color(0.44, 0.44, 0.24), PODS, 0.8)
	_add(Crop.RAPESEED, 200, 1.35, 1.0, Color(0.5, 0.42, 0.29), PODS, 0.8)
	_harvest(Crop.RAPESEED, 200.5, 236, 0.18)
	_add(Crop.RAPESEED, 246, 0.0, 0.0, Color(0.30, 0.39, 0.18), LEAVES)
	_add(Crop.RAPESEED, 275, 0.14, 0.7, Color(0.29, 0.38, 0.17), LEAVES)
	_add(Crop.RAPESEED, 300, 0.24, 1.0, Color(0.26, 0.34, 0.17), LEAVES, 0.5)
	_add(Crop.RAPESEED, 340, 0.17, 0.8, Color(0.27, 0.33, 0.20), LEAVES, 0.3)


static func _plan_row_crops() -> void:
	const MAIZE: HerbPlan.Kind = HerbPlan.Kind.MAIZE
	const BEET: HerbPlan.Kind = HerbPlan.Kind.BEET
	const POTATO: HerbPlan.Kind = HerbPlan.Kind.POTATO
	const GREEN: Color = Color(0.32, 0.41, 0.16)
	_add(Crop.MAIZE, 0, 0.0, 0.0, GREEN, MAIZE)
	_add(Crop.MAIZE, 126, 0.0, 0.0, GREEN, MAIZE)
	_add(Crop.MAIZE, 140, 0.14, 0.12, GREEN, MAIZE)
	_add(Crop.MAIZE, 160, 0.6, 0.55, Color(0.31, 0.40, 0.15), MAIZE)
	_add(Crop.MAIZE, 180, 1.5, 0.95, Color(0.25, 0.34, 0.12), MAIZE)
	_add(Crop.MAIZE, 205, 2.4, 1.0, Color(0.26, 0.33, 0.13), MAIZE)
	_add(Crop.MAIZE, 250, 2.5, 1.0, Color(0.38, 0.40, 0.18), MAIZE)
	_add(Crop.MAIZE, 278, 2.45, 1.0, Color(0.55, 0.48, 0.27), MAIZE)
	_harvest(Crop.MAIZE, 278.5, 330, 0.16)

	_add(Crop.BEET, 0, 0.0, 0.0, GREEN, BEET)
	_add(Crop.BEET, 106, 0.0, 0.0, GREEN, BEET)
	_add(Crop.BEET, 122, 0.06, 0.12, Color(0.35, 0.45, 0.19), BEET)
	_add(Crop.BEET, 150, 0.24, 0.6, Color(0.30, 0.42, 0.16), BEET)
	_add(Crop.BEET, 172, 0.45, 0.97, Color(0.26, 0.37, 0.14), BEET)
	_add(Crop.BEET, 235, 0.52, 1.0, Color(0.26, 0.35, 0.14), BEET)
	_add(Crop.BEET, 312, 0.46, 0.97, Color(0.33, 0.37, 0.17), BEET)
	_add(Crop.BEET, 312.5, 0.0, 0.0, GREEN, BEET)

	_add(Crop.POTATO, 0, 0.0, 0.0, GREEN, POTATO)
	_add(Crop.POTATO, 126, 0.0, 0.0, GREEN, POTATO)
	_add(Crop.POTATO, 142, 0.14, 0.25, Color(0.26, 0.35, 0.14), POTATO)
	_add(Crop.POTATO, 165, 0.45, 0.85, Color(0.24, 0.31, 0.12), POTATO)
	_add(Crop.POTATO, 185, 0.55, 0.97, Color(0.24, 0.31, 0.13), POTATO)
	_add(Crop.POTATO, 220, 0.45, 0.95, Color(0.32, 0.35, 0.16), POTATO)
	_add(Crop.POTATO, 248, 0.25, 0.6, Color(0.42, 0.36, 0.2), POTATO)
	_add(Crop.POTATO, 262, 0.0, 0.0, GREEN, POTATO)


static func _plan_clover() -> void:
	const MEADOW: HerbPlan.Kind = HerbPlan.Kind.MEADOW
	const LAWN: HerbPlan.Kind = HerbPlan.Kind.LAWN
	_add(Crop.CLOVER, 0, 0.08, 0.95, Color(0.31, 0.34, 0.17), LAWN)
	_add(Crop.CLOVER, 90, 0.12, 1.0, Color(0.30, 0.37, 0.15), LAWN)
	_add(Crop.CLOVER, 118, 0.34, 1.0, Color(0.27, 0.36, 0.14), MEADOW)
	_add(Crop.CLOVER, 137, 0.45, 1.0, Color(0.29, 0.37, 0.15), MEADOW)
	# Drei Schnitte im Jahr; die Narbe treibt sofort neu aus.
	_add(Crop.CLOVER, 138, 0.08, 0.95, Color(0.44, 0.45, 0.22), LAWN)
	_add(Crop.CLOVER, 178, 0.4, 1.0, Color(0.29, 0.38, 0.16), MEADOW)
	_add(Crop.CLOVER, 190, 0.45, 1.0, Color(0.31, 0.38, 0.17), MEADOW)
	_add(Crop.CLOVER, 191, 0.08, 0.95, Color(0.45, 0.45, 0.22), LAWN)
	_add(Crop.CLOVER, 245, 0.35, 1.0, Color(0.29, 0.37, 0.15), MEADOW)
	_add(Crop.CLOVER, 246, 0.08, 0.95, Color(0.42, 0.43, 0.21), LAWN)
	_add(Crop.CLOVER, 296, 0.22, 1.0, Color(0.27, 0.35, 0.14), MEADOW)
	_add(Crop.CLOVER, 335, 0.12, 1.0, Color(0.30, 0.34, 0.16), LAWN)
