class_name RoadSegment
extends Resource
## Straßenabschnitt zwischen zwei Knoten des Straßennetzes.

## Auf dieser Strecke geht die Breite der Kreuzung in die der Straße über.
const _JOINT: float = 5.0

@export var road_class: WorldTypes.RoadClass
@export var surface: WorldTypes.Surface
## Mittellinie im Abstand weniger Meter, bereits geglättet und mit Höhe.
@export var points: PackedVector3Array
## Fahrbahnbreite in Metern ohne Gehwege; zwischen Häusern die an der engsten Stelle.
@export var width: float
## So viel breiter ist die Fahrbahn, wo die Häuser weiter auseinanderstehen: gleichmäßig verteilte
## Werte vom ersten bis zum letzten Punkt. Leer bei gleichbleibender Breite.
@export var extra_width: PackedFloat32Array
@export var lanes: int = 1
@export var oneway: bool = false
@export var name: String = ""
@export var ref: String = ""
@export var speed_limit: int = 50
@export var lit: bool = false
@export var in_town: bool = false
@export var bridge: bool = false
@export var tunnel: bool = false
## Gehwegbreiten in Fahrtrichtung der Punkte; 0 = kein Gehweg.
@export var sidewalk_left: float = 0.0
@export var sidewalk_right: float = 0.0
@export var start_node: int = -1
@export var end_node: int = -1
## Länge, die am Anfang und Ende zur Kreuzungsfläche gehört.
@export var start_trim: float = 0.0
@export var end_trim: float = 0.0
## Richtung am Übergang zum folgenden Abschnitt (Null: aus den Punkten ableiten).
@export var start_tangent: Vector2
@export var end_tangent: Vector2
## Linker und rechter Punkt, an dem ein Weg vor seinem Anfang oder nach seinem Ende auf die
## Straße trifft; leer, wo er in einen anderen Weg übergeht.
@export var start_mouth: PackedVector3Array
@export var end_mouth: PackedVector3Array
## Wartepflicht gegenüber der kreuzenden Straße am jeweiligen Ende.
@export var yields_at_start: bool = false
@export var yields_at_end: bool = false
## Breite an Anfang und Ende, wo die Fahrbahn in einen breiteren Abschnitt übergeht, und die
## Strecke, auf der sie sich dorthin aufweitet; 0 ohne Übergang.
@export var start_width: float = 0.0
@export var end_width: float = 0.0
@export var start_taper: float = 0.0
@export var end_taper: float = 0.0
## Pfeile ([enum WorldTypes.Arrow]) der Fahrstreifen in Richtung der Punkte und dagegen, von
## links nach rechts. Leer, wo es nur einen Fahrstreifen gibt.
@export var arrows_forward: PackedByteArray
@export var arrows_backward: PackedByteArray


func is_drivable() -> bool:
	return WorldTypes.is_drivable(road_class)


## Rang an Kreuzungen, je kleiner, desto wichtiger. Auf- und Abfahrten ordnen sich den Straßen
## unter, die sie verbinden.
func rank() -> float:
	return WorldTypes.RoadClass.MINOR + 0.5 if road_class == WorldTypes.RoadClass.LINK else float(road_class)


## Breite an einer Stelle, die von den sichtbaren Enden [param behind] und [param ahead] Meter
## entfernt ist.
func width_at(behind: float, ahead: float) -> float:
	var usual: float = width
	if not extra_width.is_empty():
		var place: float = (start_trim + behind) / (start_trim + behind + ahead + end_trim)
		var at: float = clampf(place, 0.0, 1.0) * (extra_width.size() - 1)
		var extra: float = lerpf(extra_width[floori(at)], extra_width[ceili(at)], fposmod(at, 1.0))
		# An den Kreuzungen gilt die Breite, mit der sie anschließen.
		extra = lerpf(extra_width[0], extra, smoothstep(0.0, _JOINT, behind))
		usual += lerpf(extra_width[-1], extra, smoothstep(0.0, _JOINT, ahead))
	var result: float = usual
	if start_width > 0.0:
		result += (start_width - usual) * smoothstep(start_taper, 0.0, behind)
	if end_width > 0.0:
		result += (end_width - usual) * smoothstep(end_taper, 0.0, ahead)
	return result


## Breite am sichtbaren Anfang oder Ende.
func width_at_end(at_end: bool) -> float:
	var wanted: float = end_width if at_end else start_width
	if wanted > 0.0:
		return wanted
	return width if extra_width.is_empty() else width + extra_width[-1 if at_end else 0]


## Größte Breite im ganzen Verlauf.
func widest() -> float:
	var most: float = 0.0
	for extra: float in extra_width:
		most = maxf(most, extra)
	return maxf(width + most, maxf(start_width, end_width))


## Halbe Breite an jedem Punkt der Mittellinie.
func halves() -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	var visible: float = length() - start_trim - end_trim
	var along: float = -start_trim
	for index: int in points.size():
		if index > 0:
			along += points[index - 1].distance_to(points[index])
		result.append(width_at(along, visible - along) * 0.5)
	return result


func length() -> float:
	var total: float = 0.0
	for index: int in range(1, points.size()):
		total += points[index - 1].distance_to(points[index])
	return total
