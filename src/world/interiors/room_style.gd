class_name RoomStyle
extends RefCounted
## Oberflächen und Lampen eines Raums.

var floor_look: InteriorCanvas.Look = InteriorCanvas.Look.TILES
var floor_color: Color = Color(0.72, 0.71, 0.68)
var floor_gloss: float = 0.55
var ceiling_look: InteriorCanvas.Look = InteriorCanvas.Look.CEILING
var ceiling_color: Color = Color(0.86, 0.86, 0.85)
var wall_look: InteriorCanvas.Look = InteriorCanvas.Look.PAINT
var wall_color: Color = Color(0.86, 0.85, 0.82)
## Unterer Teil der Wand bis zu dieser Höhe in anderem Ton.
var dado_height: float = 0.0
var dado_look: InteriorCanvas.Look = InteriorCanvas.Look.PAINT
var dado_color: Color = Color.WHITE
var dado_gloss: float = 0.3
var skirting_color: Color = Color(0.45, 0.45, 0.45)
var sill_color: Color = Color(0.78, 0.77, 0.74)
## Hausfarbe für Schilder, Theken und Kleidung.
var accent: Color = Color(0.15, 0.32, 0.55)
var wood: Color = Color(0.53, 0.4, 0.27)
var lamp_pitch: Vector2 = Vector2(2.5, 2.5)
## Halbe Kantenlängen der Leuchten.
var lamp_half: Vector2 = Vector2(0.3, 0.3)
var warmth: float = 0.15
var brightness: float = 1.0


static func create(plan: InteriorPlan) -> RoomStyle:
	var style: RoomStyle = RoomStyle.new()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = plan.seed_value + 77
	style.accent = _accent_of(plan, random)
	match plan.kind:
		InteriorPlan.Kind.MARKET:
			style.lamp_pitch = Vector2(3.1, 1.875)
			style.lamp_half = Vector2(0.075, 0.86)
			style.warmth = 0.05
			style.skirting_color = Color(0.3, 0.3, 0.31)
			style.brightness = 1.12
			if plan.height < 3.0:
				style.lamp_pitch = Vector2(2.5, 1.875)
		InteriorPlan.Kind.CLOTHES:
			style._use_planks(Color(0.6, 0.55, 0.48))
			style.brightness = 1.08
		InteriorPlan.Kind.BAKERY:
			style.floor_color = Color(0.56, 0.47, 0.38)
			style.warmth = 0.55
			style.wall_color = Color(0.9, 0.84, 0.72)
			style.lamp_half = Vector2(0.12, 0.12)
			style.lamp_pitch = Vector2(1.25, 1.25)
		InteriorPlan.Kind.BANK:
			style.floor_color = Color(0.5, 0.49, 0.47)
			style.floor_gloss = 0.75
		InteriorPlan.Kind.GASTRO:
			style._use_planks(Color(0.44, 0.32, 0.22))
			style.ceiling_look = InteriorCanvas.Look.PAINT
			style.ceiling_color = Color(0.87, 0.83, 0.75)
			style.wall_color = [Color(0.85, 0.77, 0.62), Color(0.78, 0.66, 0.52), Color(0.82, 0.8, 0.74)][random.randi() % 3]
			style.dado_height = 1.05
			style.dado_look = InteriorCanvas.Look.WOOD
			style.dado_color = Color(0.45, 0.32, 0.21)
			style.warmth = 0.85
			style.brightness = 0.8
			style.lamp_pitch = Vector2(2.2, 2.2)
		InteriorPlan.Kind.SALON:
			style.floor_color = Color(0.34, 0.34, 0.35)
			style.wall_color = Color(0.88, 0.87, 0.86)
		InteriorPlan.Kind.OFFICE:
			style.floor_look = InteriorCanvas.Look.CARPET
			style.floor_color = Color(0.33, 0.37, 0.42)
			style.floor_gloss = 0.0
		InteriorPlan.Kind.WORKSHOP:
			style.floor_look = InteriorCanvas.Look.CONCRETE
			style.floor_color = Color(0.52, 0.52, 0.51)
			style.floor_gloss = 0.35
			style.ceiling_look = InteriorCanvas.Look.CEILING
			style.ceiling_color = Color(0.66, 0.67, 0.68)
			style.lamp_pitch = Vector2(3.75, 2.5)
			style.lamp_half = Vector2(0.09, 0.75)
			style.dado_height = 1.5
			style.dado_look = InteriorCanvas.Look.BRICK
			style.dado_color = Color(0.72, 0.73, 0.73)
			style.dado_gloss = 0.5
		InteriorPlan.Kind.HALL:
			style._use_planks(Color(0.6, 0.47, 0.34))
			style.accent = Color(0.2, 0.25, 0.34)
			style.dado_height = 2.2
			style.dado_look = InteriorCanvas.Look.WOOD
			style.dado_color = Color(0.6, 0.48, 0.36)
			style.warmth = 0.4
			style.lamp_pitch = Vector2(3.125, 3.125)
			style.lamp_half = Vector2(0.31, 0.31)
		InteriorPlan.Kind.SHOWROOM:
			style.brightness = 1.1
			style.warmth = 0.2
			if plan.building.trade in ["Autohaus", "Autovermietung", "Motorräder", "Badstudio", "Fliesen"]:
				style.floor_color = Color(0.62, 0.62, 0.61)
				style.floor_gloss = 0.85
			else:
				style._use_planks(Color(0.57, 0.46, 0.34))
		InteriorPlan.Kind.GYM:
			style.floor_look = InteriorCanvas.Look.CARPET
			style.floor_color = Color(0.17, 0.18, 0.19)
			style.floor_gloss = 0.05
			style.wall_color = Color(0.62, 0.63, 0.64)
			style.dado_height = 1.1
			style.dado_color = style.accent
			style.lamp_pitch = Vector2(3.1, 2.5)
			style.lamp_half = Vector2(0.075, 0.86)
		_:
			if random.randf() < 0.5:
				style._use_planks(Color(0.52, 0.39, 0.26))
			style.warmth = 0.3
	return style


func _use_planks(color: Color) -> void:
	floor_look = InteriorCanvas.Look.PLANKS
	floor_color = color
	floor_gloss = 0.4
	skirting_color = color * 0.9


## Bekannte Häuser haben ihre Farbe, alle anderen eine gewürfelte.
static func _accent_of(plan: InteriorPlan, random: RandomNumberGenerator) -> Color:
	const KNOWN: Dictionary[String, Color] = {
		"Lidl": Color(0.05, 0.22, 0.55), "Netto": Color(0.8, 0.12, 0.1), "KiK": Color(0.78, 0.09, 0.12),
		"Sparkasse": Color(0.78, 0.07, 0.08), "Volksbank": Color(0.04, 0.24, 0.5), "Aral": Color(0.05, 0.36, 0.68),
		"Apotheke": Color(0.72, 0.08, 0.1), "Raiffeisen": Color(0.1, 0.42, 0.2), "Feuerwehr": Color(0.72, 0.08, 0.06),
		"EDEKA": Color(0.1, 0.25, 0.55), "REWE": Color(0.72, 0.06, 0.1), "Kaufland": Color(0.78, 0.08, 0.1),
		"Norma": Color(0.75, 0.1, 0.1), "ROSSMANN": Color(0.72, 0.05, 0.08), "Rossmann": Color(0.72, 0.05, 0.08),
		"dm Drogerie": Color(0.12, 0.2, 0.5), "Decathlon": Color(0.1, 0.25, 0.65), "H&M": Color(0.75, 0.05, 0.08),
		"C&A": Color(0.1, 0.25, 0.55), "Woolworth": Color(0.75, 0.08, 0.1), "Action": Color(0.1, 0.3, 0.62),
		"Vodafone": Color(0.8, 0.05, 0.08), "Telekom": Color(0.78, 0.05, 0.42), "Deichmann": Color(0.05, 0.4, 0.28),
		"Fressnapf": Color(0.2, 0.5, 0.15), "JYSK": Color(0.1, 0.2, 0.45), "Bauhaus": Color(0.72, 0.08, 0.1),
		"Roller": Color(0.78, 0.1, 0.08), "Intersport": Color(0.08, 0.22, 0.55), "Hilti": Color(0.75, 0.05, 0.08),
		"Post": Color(0.8, 0.62, 0.05),
	}
	const OTHERS: PackedColorArray = [
		Color(0.16, 0.36, 0.3), Color(0.5, 0.16, 0.14), Color(0.17, 0.29, 0.47), Color(0.5, 0.37, 0.2),
		Color(0.36, 0.2, 0.34), Color(0.25, 0.4, 0.17),
	]
	var full: String = plan.building.sign_text() + " " + plan.building.trade
	for key: String in KNOWN:
		if full.contains(key):
			return KNOWN[key].lerp(Color(0.35, 0.35, 0.35), 0.12)
	return OTHERS[random.randi() % OTHERS.size()]
