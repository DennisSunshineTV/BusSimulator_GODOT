class_name SportsPlanner
extends RefCounted
## Sportplätze: Belag nach Sportart, Spielfelder mit Linien, Tore, Netze und Flutlicht.

## Belag, wenn die Karte keinen nennt. Rasenplätze sind keine befestigte Fläche und fehlen hier.
const _SURFACES: Dictionary[String, WorldTypes.Surface] = {
	"tennis": WorldTypes.Surface.CLAY, "volleyball": WorldTypes.Surface.SAND,
	"beachvolleyball": WorldTypes.Surface.SAND, "skateboard": WorldTypes.Surface.ASPHALT,
	"basketball": WorldTypes.Surface.ASPHALT, "equestrian": WorldTypes.Surface.SAND,
}
const _COURTS: Dictionary[String, CourtData.Kind] = {
	"soccer": CourtData.Kind.SOCCER, "tennis": CourtData.Kind.TENNIS,
	"volleyball": CourtData.Kind.VOLLEY, "beachvolleyball": CourtData.Kind.VOLLEY,
}
## Auslauf zwischen Außenlinie und Rand, längs und quer.
const _MARGINS: Dictionary[CourtData.Kind, Vector2] = {
	CourtData.Kind.SOCCER: Vector2(2.5, 2.0), CourtData.Kind.TENNIS: Vector2(4.0, 2.2),
	CourtData.Kind.VOLLEY: Vector2(2.0, 1.5),
}

var courts: Array[CourtData] = []

var _fixtures: FixturePlanner


func _init(fixtures: FixturePlanner) -> void:
	_fixtures = fixtures


## Belag eines Sportplatzes aus [enum WorldTypes.Surface] oder -1 für Rasen.
static func surface_of(area: OsmExtract.Area) -> int:
	match area.tag("surface"):
		"artificial_turf":
			return WorldTypes.Surface.TURF
		"grass":
			return -1
		"clay", "tartan":
			return WorldTypes.Surface.CLAY
		"sand", "fine_gravel":
			return WorldTypes.Surface.SAND
		"asphalt", "concrete":
			return WorldTypes.Surface.ASPHALT
	return _SURFACES.get(area.tag("sport"), -1)


static func is_pitch(area: OsmExtract.Area) -> bool:
	return area.tag("leisure") == "pitch" and area.outer.size() > 2


## Rasenplätze als Flächen für [YardLeveler]; sie werden nur eingeebnet.
static func lawns(areas: Array[OsmExtract.Area]) -> Array[YardData]:
	var result: Array[YardData] = []
	for area: OsmExtract.Area in areas:
		if is_pitch(area) and area.tag("sport") == "soccer" and surface_of(area) < 0:
			var lawn: YardData = YardData.new()
			lawn.kind = WorldTypes.YardKind.SPORTS
			lawn.outline = area.outer
			result.append(lawn)
	return result


func plan(areas: Array[OsmExtract.Area], bounds: Rect2) -> void:
	for area: OsmExtract.Area in areas:
		if not is_pitch(area) or not bounds.encloses(RoadCorridors.bounds_of(area.outer)):
			continue
		if _COURTS.has(area.tag("sport")):
			_add_courts(_COURTS[area.tag("sport")], area.outer)
		elif area.tag("sport") == "skateboard":
			_add_ramps(area.outer)


## Kleinstes Rechteck um den Umriss: Mitte, Längsrichtung und halbe Größe.
static func _frame_of(outline: PackedVector2Array) -> Array[Vector2]:
	var best: float = INF
	var result: Array[Vector2] = []
	for index: int in outline.size():
		var along: Vector2 = (outline[index] - outline[index - 1]).normalized()
		if along.is_zero_approx():
			continue
		var frame: Transform2D = Transform2D(along, along.orthogonal(), Vector2.ZERO)
		var box: Rect2 = RoadCorridors.bounds_of(frame.affine_inverse() * outline)
		if box.get_area() < best:
			best = box.get_area()
			var half: Vector2 = box.size * 0.5
			result = [frame * box.get_center(), along, half]
			if half.y > half.x:
				result = [frame * box.get_center(), along.orthogonal(), Vector2(half.y, half.x)]
	return result


## Füllt die Fläche mit Feldern der üblichen Größe; Fußballfelder richten sich nach dem Platz.
func _add_courts(kind: CourtData.Kind, outline: PackedVector2Array) -> void:
	var frame: Array[Vector2] = _frame_of(outline)
	var room: Vector2 = frame[2] * 2.0
	var along: Vector2 = frame[1]
	var usual: Vector2 = CourtData.SIZES[kind]
	var margin: Vector2 = _MARGINS[kind]
	if kind == CourtData.Kind.SOCCER:
		_add_court(kind, frame[0], along, (room - margin * 2.0).min(usual))
		return
	var needed: Vector2 = usual + margin * 2.0
	if room.x < needed.x - 3.0 or room.y < needed.y - 3.0:
		return
	# Mehrere Tennisplätze liegen nebeneinander, meist quer zur langen Seite der Anlage.
	var turned: int = floori(room.x / needed.y) * floori(room.y / needed.x)
	var straight: int = floori(room.x / needed.x) * floori(room.y / needed.y)
	if turned > straight:
		along = along.orthogonal()
		room = Vector2(room.y, room.x)
	var grid: Vector2i = Vector2i((room / needed).floor()).maxi(1)
	for x: int in grid.x:
		for y: int in grid.y:
			var offset: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(grid) - Vector2(0.5, 0.5)
			var center: Vector2 = (
				frame[0] + along * offset.x * room.x + along.orthogonal() * offset.y * room.y
			)
			if Geometry2D.is_point_in_polygon(center, outline):
				_add_court(kind, center, along, usual)


func _add_court(kind: CourtData.Kind, center: Vector2, along: Vector2, size: Vector2) -> void:
	var court: CourtData = CourtData.new()
	court.kind = kind
	court.center = center
	court.along = along
	court.size = size
	courts.append(court)
	match kind:
		CourtData.Kind.TENNIS:
			_fixtures.add(Fixture.Kind.TENNIS_NET, center, along)
		CourtData.Kind.VOLLEY:
			_fixtures.add(Fixture.Kind.VOLLEY_NET, center, along)
		CourtData.Kind.SOCCER:
			const FULL_LENGTH: float = 75.0
			var goal: Fixture.Kind = (
				Fixture.Kind.GOAL if size.x > FULL_LENGTH else Fixture.Kind.SMALL_GOAL
			)
			for end: float in [-1.0, 1.0] as Array[float]:
				_fixtures.add(goal, center + along * size.x * 0.5 * end, -along * end)
				if size.x < FULL_LENGTH:
					continue
				for side: float in [-1.0, 1.0] as Array[float]:
					var foot: Vector2 = (
						center + along * size.x * 0.3 * end + along.orthogonal() * (size.y * 0.5 + 3.4) * side
					)
					if _fixtures.is_clear(foot, 0.8):
						_fixtures.add(Fixture.Kind.FLOODLIGHT, foot, foot.direction_to(center))


## Rampen, Kasten und Geländer einer Skateanlage.
func _add_ramps(outline: PackedVector2Array) -> void:
	var frame: Array[Vector2] = _frame_of(outline)
	for end: float in [-1.0, 1.0] as Array[float]:
		_fixtures.add(Fixture.Kind.RAMP, frame[0] + frame[1] * (frame[2].x - 3.5) * end, -frame[1] * end)
	_fixtures.add(Fixture.Kind.SKATE_BOX, frame[0], frame[1].orthogonal())
