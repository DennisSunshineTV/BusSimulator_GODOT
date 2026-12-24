class_name BridgeSpans
extends RefCounted
## Brückenzüge im Straßennetz. Sie verlaufen gestreckt von Widerlager zu Widerlager; die
## gewöhnliche Glättung käme auf langen Brücken nicht zum Ende und ließe sie durchhängen.


## Brückenzug zwischen zwei Stellen, an denen er aufliegt oder sich verzweigt.
class Span:
	extends RefCounted
	var samples: PackedInt32Array
	## Strecke vom ersten Stützpunkt, zuletzt die ganze Länge.
	var distances: PackedFloat32Array


## Verzweigung auf einer Brücke mit den Enden der Züge, die dort zusammenlaufen.
class Fork:
	extends RefCounted
	var sample: int
	var ends: PackedInt32Array
	var weights: PackedFloat32Array


var _profile: RoadProfile
var _spans: Array[Span] = []
var _forks: Array[Fork] = []


static func create(profile: RoadProfile) -> BridgeSpans:
	var bridges: BridgeSpans = BridgeSpans.new()
	bridges._profile = profile
	for sample: int in profile.positions.size():
		if not bridges._is_hanging(sample):
			bridges._add_spans_from(sample)
	return bridges


## Ob ein Stützpunkt zwischen zwei anderen auf einer Brücke liegt.
func _is_hanging(sample: int) -> bool:
	return _profile.is_lifted(sample) and _profile.links_at(sample).size() == 2


func _add_spans_from(sample: int) -> void:
	var links: Array[RoadProfile.Link] = _profile.links_at(sample)
	var fork: Fork = Fork.new()
	fork.sample = sample
	for number: int in links.size():
		var span: Span = _follow(sample, links[number])
		fork.ends.append(span.samples[-1])
		fork.weights.append(_profile.share_of(sample, number) * span.distances[1] / span.distances[-1])
		# Jeder Zug wird von beiden Enden aus gefunden.
		if span.samples.size() > 2 and span.samples[-1] >= sample:
			_spans.append(span)
	if _profile.is_lifted(sample) and links.size() > 2:
		_forks.append(fork)


func _follow(sample: int, link: RoadProfile.Link) -> Span:
	var span: Span = Span.new()
	span.samples = [sample]
	span.distances = [0.0]
	var here: int = sample
	while true:
		here = link.other(here)
		span.samples.append(here)
		span.distances.append(span.distances[-1] + link.length)
		if here == sample or not _is_hanging(here):
			break
		var links: Array[RoadProfile.Link] = _profile.links_at(here)
		link = links[1] if links[0] == link else links[0]
	return span


## Spannt alle Brücken zwischen die Höhen ihrer Widerlager; Verzweigungen gleichen sich aus.
func stretch(heights: PackedFloat32Array) -> void:
	const PASSES: int = 200
	for _pass: int in PASSES:
		var largest: float = 0.0
		for fork: Fork in _forks:
			var sum: float = 0.0
			var total: float = 0.0
			for number: int in fork.ends.size():
				sum += heights[fork.ends[number]] * fork.weights[number]
				total += fork.weights[number]
			largest = maxf(largest, absf(sum / total - heights[fork.sample]))
			heights[fork.sample] = sum / total
		if largest < 0.001:
			break
	for span: Span in _spans:
		var from: float = heights[span.samples[0]]
		var to: float = heights[span.samples[-1]]
		for number: int in range(1, span.samples.size() - 1):
			heights[span.samples[number]] = lerpf(from, to, span.distances[number] / span.distances[-1])
