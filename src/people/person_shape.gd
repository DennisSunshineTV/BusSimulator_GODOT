class_name PersonShape
extends RefCounted
## Maße und Erscheinung eines Menschen, vollständig aus einer Zahl abgeleitet.
##
## Längen sind Anteile der Körpergröße, wenn nicht anders angegeben. Der Mensch blickt nach -Z,
## links ist -X.

enum Age { CHILD, TEEN, ADULT, SENIOR }
enum Top { TSHIRT, SHIRT, SWEATER, HOODIE, JACKET, COAT }
enum Bottom { TROUSERS, JEANS, SHORTS, SKIRT }
enum Hair { CROP, SHORT, PARTED, CURLY, BOB, LONG, PONYTAIL, BUN, BALD }
enum Headwear { NONE, CAP, BEANIE }
enum Bag { NONE, BACKPACK, SHOULDER }

const _SKIN: PackedColorArray = [
	Color(0.82, 0.645, 0.55), Color(0.78, 0.59, 0.485), Color(0.85, 0.69, 0.605), Color(0.71, 0.52, 0.405),
	Color(0.585, 0.395, 0.285), Color(0.42, 0.275, 0.195), Color(0.3, 0.195, 0.14),
]
## Ab hier dunkle Haut mit dunklen Haaren und Augen.
const DARK_SKIN: float = 0.6
const _SKIN_SHARES: PackedFloat32Array = [0.28, 0.24, 0.2, 0.12, 0.08, 0.05, 0.03]
const _HAIR: PackedColorArray = [
	Color(0.13, 0.09, 0.065), Color(0.24, 0.15, 0.09), Color(0.36, 0.23, 0.13), Color(0.55, 0.38, 0.2),
	Color(0.72, 0.55, 0.32), Color(0.42, 0.17, 0.08), Color(0.055, 0.05, 0.05),
]
const _GRAY: PackedColorArray = [Color(0.62, 0.61, 0.59), Color(0.8, 0.79, 0.77), Color(0.42, 0.41, 0.4)]
const _MUTED: PackedColorArray = [
	Color(0.12, 0.14, 0.19), Color(0.2, 0.22, 0.24), Color(0.33, 0.35, 0.36), Color(0.36, 0.29, 0.21),
	Color(0.17, 0.24, 0.19), Color(0.42, 0.13, 0.13), Color(0.14, 0.24, 0.38), Color(0.08, 0.08, 0.09),
	Color(0.55, 0.48, 0.37), Color(0.27, 0.2, 0.3),
]
const _BRIGHT: PackedColorArray = [
	Color(0.86, 0.86, 0.84), Color(0.75, 0.22, 0.2), Color(0.2, 0.42, 0.66), Color(0.88, 0.67, 0.25),
	Color(0.32, 0.55, 0.42), Color(0.85, 0.55, 0.55), Color(0.5, 0.68, 0.8), Color(0.92, 0.88, 0.76),
	Color(0.45, 0.3, 0.5), Color(0.16, 0.17, 0.19),
]
const _DENIM: PackedColorArray = [Color(0.13, 0.2, 0.33), Color(0.22, 0.32, 0.47), Color(0.08, 0.1, 0.16)]
const _TROUSERS: PackedColorArray = [
	Color(0.07, 0.07, 0.08), Color(0.2, 0.2, 0.21), Color(0.41, 0.35, 0.26), Color(0.12, 0.15, 0.22),
	Color(0.24, 0.26, 0.2),
]
const _SHOES: PackedColorArray = [
	Color(0.06, 0.055, 0.05), Color(0.8, 0.8, 0.79), Color(0.23, 0.14, 0.08), Color(0.25, 0.27, 0.3),
]

## Aus dieser Zahl entsteht der ganze Mensch.
var number: int
## Körpergröße in Metern.
var height: float
## -1 schlank bis 1 kräftig.
var build: float
## Körperform: 0 breite Schultern, 1 breite Hüfte und Büste.
var curves: float
var age: Age
## Welche der Kopfformen.
var face: int
var beard: float

var top: Top
## Jacke oder Mantel offen getragen.
var is_top_open: bool
## Abgesteppte Winterjacke.
var is_quilted: bool
var bottom: Bottom
var hair: Hair
var headwear: Headwear
var bag: Bag
var has_scarf: bool
var has_gloves: bool
var has_glasses: bool
var has_tights: bool
## Turnschuhe mit heller Sohle statt Lederschuhe.
var has_trainers: bool
## Schnitt der Hose: 0 eng, 1 weit.
var fit: float
## Muster des Oberteils: 0 einfarbig, 1 Streifen, 2 Karo.
var pattern: int

var skin: Color
var hair_color: Color
var top_color: Color
## Unter offener Jacke oder am Kragen.
var inner_color: Color
var bottom_color: Color
var shoe_color: Color
var accessory_color: Color


## Mensch Nummer [param p_number], gekleidet für [param temperature] in °C.
static func create(p_number: int, temperature: float) -> PersonShape:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	# Benachbarte Startwerte gäben ähnliche erste Zufallszahlen.
	random.seed = hash(p_number * 7919 + 13)
	var shape: PersonShape = PersonShape.new()
	shape.number = p_number
	var draw: float = random.randf()
	shape.age = Age.CHILD if draw < 0.08 else Age.TEEN if draw < 0.26 else Age.ADULT if draw < 0.76 else Age.SENIOR
	var is_female: bool = random.randf() < 0.52
	shape._measure(random, is_female)
	shape._groom(random, is_female)
	shape._dress(random, is_female, temperature)
	return shape


func _measure(random: RandomNumberGenerator, is_female: bool) -> void:
	height = random.randfn(1.655, 0.055) if is_female else random.randfn(1.785, 0.06)
	build = clampf(random.randfn(0.0, 0.42), -0.8, 1.0)
	curves = random.randf_range(0.7, 1.0) if is_female else random.randf_range(0.0, 0.12)
	match age:
		Age.CHILD:
			height = random.randf_range(1.26, 1.48)
			build = clampf(build * 0.6 - 0.2, -0.8, 0.5)
			curves *= 0.15
		Age.TEEN:
			height *= random.randf_range(0.93, 1.0)
			build = clampf(build - 0.25, -0.8, 0.7)
			curves *= 0.7
		Age.SENIOR:
			height *= 0.965
			build = clampf(build + 0.25, -0.6, 1.0)
	height = clampf(height, 1.24, 1.96)
	face = random.randi_range(0, 3) + (4 if is_female else 0)


func _groom(random: RandomNumberGenerator, is_female: bool) -> void:
	skin = _SKIN[random.rand_weighted(_SKIN_SHARES)]
	hair_color = _HAIR[random.randi_range(0, _HAIR.size() - 1)]
	if skin.v < DARK_SKIN:
		hair_color = _HAIR[6]
	if age == Age.SENIOR and random.randf() < 0.85:
		hair_color = _GRAY[random.randi_range(0, _GRAY.size() - 1)]
	if is_female:
		hair = [Hair.BOB, Hair.LONG, Hair.PONYTAIL, Hair.LONG, Hair.BUN, Hair.CURLY][random.randi_range(0, 5)] as Hair
		if age == Age.SENIOR:
			hair = [Hair.CURLY, Hair.BOB, Hair.SHORT][random.randi_range(0, 2)] as Hair
	else:
		hair = [Hair.CROP, Hair.SHORT, Hair.PARTED, Hair.SHORT, Hair.CURLY][random.randi_range(0, 4)] as Hair
		if age >= Age.ADULT:
			if random.randf() < 0.18:
				hair = Hair.BALD
			beard = random.randf_range(0.3, 1.0) if random.randf() < 0.4 else random.randf_range(0.0, 0.18)


func _dress(random: RandomNumberGenerator, is_female: bool, temperature: float) -> void:
	var is_cold: bool = temperature < 9.0
	var is_warm: bool = temperature > 20.0
	if is_cold:
		top = Top.COAT if random.randf() < 0.4 and age >= Age.ADULT else Top.JACKET
	elif is_warm:
		top = Top.TSHIRT if random.randf() < 0.65 else Top.SHIRT
	else:
		top = [Top.SWEATER, Top.HOODIE, Top.JACKET, Top.SHIRT, Top.JACKET][random.randi_range(0, 4)] as Top
		if top == Top.HOODIE and age == Age.SENIOR:
			top = Top.SWEATER
	bottom = Bottom.JEANS if random.randf() < 0.55 and age != Age.SENIOR else Bottom.TROUSERS
	if is_warm and random.randf() < 0.35:
		bottom = Bottom.SKIRT if is_female else Bottom.SHORTS
	elif is_female and not is_cold and random.randf() < 0.12:
		bottom = Bottom.SKIRT
	var palette: PackedColorArray = _MUTED if top in [Top.JACKET, Top.COAT] or age == Age.SENIOR else _BRIGHT
	top_color = _vary(random, palette[random.randi_range(0, palette.size() - 1)])
	inner_color = _vary(random, _BRIGHT[random.randi_range(0, _BRIGHT.size() - 1)])
	pattern = 0
	if top == Top.SHIRT and random.randf() < 0.5:
		pattern = 2
	elif top in [Top.TSHIRT, Top.SWEATER] and random.randf() < 0.25:
		pattern = 1
	var legs: PackedColorArray = _DENIM if bottom == Bottom.JEANS else _TROUSERS
	bottom_color = _vary(random, legs[random.randi_range(0, legs.size() - 1)])
	shoe_color = _SHOES[random.randi_range(0, _SHOES.size() - 1)]
	accessory_color = _vary(random, _MUTED[random.randi_range(0, _MUTED.size() - 1)])
	headwear = Headwear.NONE
	if is_cold and random.randf() < 0.45:
		headwear = Headwear.BEANIE
	elif not is_cold and not is_female and random.randf() < 0.14:
		headwear = Headwear.CAP
	var wants_bag: float = random.randf()
	bag = Bag.NONE
	if age <= Age.TEEN:
		bag = Bag.BACKPACK if wants_bag < 0.8 else Bag.NONE
	elif wants_bag < 0.25:
		bag = Bag.BACKPACK
	elif is_female and wants_bag < 0.75:
		bag = Bag.SHOULDER
	is_top_open = top == Top.JACKET and random.randf() < (0.2 if is_cold else 0.6)
	is_quilted = top == Top.JACKET and is_cold and random.randf() < 0.65
	has_trainers = random.randf() < [0.95, 0.95, 0.6, 0.25][age]
	if not has_trainers:
		shoe_color = _SHOES[[0, 2, 0][random.randi_range(0, 2)]]
	has_scarf = is_cold and random.randf() < 0.5
	has_tights = temperature < 17.0
	has_gloves = temperature < 4.0 and random.randf() < 0.5
	has_glasses = random.randf() < (0.6 if age == Age.SENIOR else 0.2)
	fit = random.randf_range(0.0, 1.0) if age != Age.TEEN else random.randf_range(0.0, 0.5)


static func _vary(random: RandomNumberGenerator, color: Color) -> Color:
	return Color.from_hsv(
		fposmod(color.h + random.randf_range(-0.012, 0.012), 1.0),
		clampf(color.s * random.randf_range(0.85, 1.1), 0.0, 1.0),
		clampf(color.v * random.randf_range(0.88, 1.12), 0.0, 1.0)
	)


## Kinder haben im Verhältnis größere Köpfe und kürzere Beine.
func childishness() -> float:
	return clampf((1.62 - height) / 0.4, 0.0, 1.0) if age <= Age.TEEN else 0.0


func is_sleeve_short() -> bool:
	return top == Top.TSHIRT
