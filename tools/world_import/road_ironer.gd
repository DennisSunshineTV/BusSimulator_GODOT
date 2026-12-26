class_name RoadIroner
extends RefCounted
## Bügelt zum Schluss Knicke im Höhenverlauf der Straßen aus. Sie bleiben übrig, wo sich die
## Vorgaben dicht aufeinanderfolgender Einmündungen widersprechen.

## Größte Änderung der Steigung an einem Stützpunkt.
const _SHARPEST: float = 0.04
const _PASSES: int = 400


## Jeder Durchgang betrachtet nur noch Punkte, neben denen sich etwas verschoben hat.
static func iron(profile: RoadProfile) -> void:
	var open: Dictionary[int, bool] = {}
	for sample: int in profile.positions.size():
		if _is_free(profile, sample):
			open[sample] = true
	for _pass: int in _PASSES:
		var next: Dictionary[int, bool] = {}
		for sample: int in open:
			if not _straighten(profile, sample):
				continue
			for link: RoadProfile.Link in profile.links_at(sample):
				if _is_free(profile, link.other(sample)):
					next[link.other(sample)] = true
			next[sample] = true
		open = next
		if open.is_empty():
			return


## Verschiebt einen Punkt, bis der Knick dort klein genug ist; false, wenn er es schon war.
static func _straighten(profile: RoadProfile, sample: int) -> bool:
	const SHORTEST: float = 0.5
	const STEEP: float = 0.12
	const EVEN: float = 0.004
	var heights: PackedFloat32Array = profile.heights
	var links: Array[RoadProfile.Link] = profile.links_at(sample)
	var before: float = 1.0 / maxf(links[0].length, SHORTEST)
	var after: float = 1.0 / maxf(links[1].length, SHORTEST)
	var rise: float = (heights[sample] - heights[links[0].other(sample)]) * before
	var next_rise: float = (heights[links[1].other(sample)] - heights[sample]) * after
	var bend: float = next_rise - rise
	# An Steilstücken größerer Straßen verteilt sich die Steigung auf die ganze Länge.
	var is_steep: bool = (
		links[0].road_class <= WorldTypes.RoadClass.MINOR and maxf(absf(rise), absf(next_rise)) > STEEP
	)
	var allowed: float = EVEN if is_steep else _SHARPEST
	if absf(bend) <= allowed:
		return false
	heights[sample] += (bend - signf(bend) * allowed * 0.95) / (before + after)
	return true


## Kreuzungen, ebene Flächen daneben, Brücken, Autobahnen und Wege bleiben, wie sie sind.
static func _is_free(profile: RoadProfile, sample: int) -> bool:
	if profile.links[sample].size() != 2 or profile.held[sample] == 1 or profile.is_lifted(sample):
		return false
	for link: RoadProfile.Link in profile.links_at(sample):
		if link.road_class < WorldTypes.RoadClass.MAIN or not WorldTypes.is_drivable(link.road_class):
			return false
	return true
