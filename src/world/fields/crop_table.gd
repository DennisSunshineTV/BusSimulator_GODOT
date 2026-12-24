class_name CropTable
extends RefCounted
## Zustand aller Früchte als kleine Textur, die Gelände, Bodenpflanzen und Horizont gemeinsam
## lesen. Zeile: Fruchtbyte aus [FieldCode]. Spalten:
## 0 = Farbe (linear) und Bodendeckung, 1 = Höhe, Reihenabstand, Fahrgassen, Boden,
## 2 = Pflanze und Anteil der Büschel.

const COLUMNS: int = 3
const ROWS: int = FieldCode.VARIANTS << FieldCode.CROP_BITS

var texture: ImageTexture

var _day: int = -1


func _init() -> void:
	texture = ImageTexture.create_from_image(_draw(0))


## Aktualisiert die Tabelle, wenn ein neuer Tag beginnt.
func apply(day: int) -> void:
	if day == _day:
		return
	_day = day
	texture.update(_draw(day))


static func _draw(day: int) -> Image:
	var values: PackedFloat32Array = []
	values.resize(COLUMNS * ROWS * 4)
	for row: int in ROWS:
		var crop: CropCalendar.Crop = FieldCode.crop_of(row) as CropCalendar.Crop
		if crop == CropCalendar.Crop.NONE:
			continue
		var stage: CropCalendar.Stage = CropCalendar.stage(crop, day, FieldCode.variant_of(row))
		var color: Color = stage.color.srgb_to_linear()
		var at: int = row * COLUMNS * 4
		for value: float in [
			color.r, color.g, color.b, stage.cover, stage.height, stage.row, stage.tracks,
			float(stage.soil), float(stage.plant), _tuft_share(stage), 0.0, 0.0
		] as Array[float]:
			values[at] = value
			at += 1
	return Image.create_from_data(COLUMNS, ROWS, false, Image.FORMAT_RGBAF, values.to_byte_array())


## Hohe Pflanzen brauchen weniger Büschel, um den Bestand zu schließen.
static func _tuft_share(stage: CropCalendar.Stage) -> float:
	match stage.plant:
		HerbPlan.Kind.MAIZE:
			return 0.4
		HerbPlan.Kind.RAPESEED, HerbPlan.Kind.PODS:
			return 0.55
	return maxf(stage.cover, 0.75) if stage.height > 0.0 else 0.0
