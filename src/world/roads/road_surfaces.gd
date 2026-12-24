class_name RoadSurfaces
extends RefCounted
## Flächen aller Straßen einer Kachel in Kachelkoordinaten, für Bild und Kollision.

enum Part { SLABS, PAVERS, TARMAC, STONE, VERGE, CONCRETE, METAL }

## Beläge in der Reihenfolge von [enum StreetCharacter.Walk].
const WALKS: Array[Part] = [Part.SLABS, Part.PAVERS, Part.TARMAC]

var origin: Vector3
var roads: Dictionary[WorldTypes.Surface, SurfaceBuilder] = {}
## Hauptstraßen quer über Kreuzungen, nur für das Bild.
var through: Dictionary[WorldTypes.Surface, SurfaceBuilder] = {}
var parts: Array[SurfaceBuilder] = []
## Böschungen unter anschließenden Höfen: nicht gezeichnet, geben ihnen aber die Höhe vor.
var covered: SurfaceBuilder = SurfaceBuilder.new()


func _init(p_origin: Vector3) -> void:
	origin = p_origin
	for _part: int in Part.size():
		parts.append(SurfaceBuilder.new())


func road(surface: WorldTypes.Surface) -> SurfaceBuilder:
	if not roads.has(surface):
		roads[surface] = SurfaceBuilder.new()
	return roads[surface]


func through_road(surface: WorldTypes.Surface) -> SurfaceBuilder:
	if not through.has(surface):
		through[surface] = SurfaceBuilder.new()
	return through[surface]


## Gehwege, Bordsteine und Rinnen.
func walks() -> Array[SurfaceBuilder]:
	var result: Array[SurfaceBuilder] = [parts[Part.STONE]]
	for part: Part in WALKS:
		result.append(parts[part])
	return result


## Befestigte Flächen: Fahrbahnen, Gehwege und Brückenkappen.
func paved() -> Array[SurfaceBuilder]:
	var result: Array[SurfaceBuilder] = walks()
	result.append_array(roads.values())
	result.append(parts[Part.CONCRETE])
	return result
