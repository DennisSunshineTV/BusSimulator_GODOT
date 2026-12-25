class_name ScoreBar
extends Control
## Teilwertung mit Namen, Punkten und Balken.

const _HEIGHT: float = 50.0

var _caption: String
var _score: float
## Füllt sich beim Öffnen von 0 bis 1.
var _share: float = 0.0


static func create(caption: String, score: float) -> ScoreBar:
	var bar: ScoreBar = ScoreBar.new()
	bar._caption = caption
	bar._score = score
	bar.custom_minimum_size.y = _HEIGHT
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


func fill(seconds: float, delay: float) -> void:
	var tween: Tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_share, 0.0, 1.0, seconds).set_delay(delay)


func _set_share(share: float) -> void:
	_share = share
	queue_redraw()


## Farbe einer Wertung von 0 bis 100.
static func color_of(score: float) -> Color:
	const FAIR: float = 55.0
	const FINE: float = 80.0
	return UiStyle.GOOD if score >= FINE else UiStyle.ACCENT if score >= FAIR else UiStyle.BAD


func _draw() -> void:
	const THICKNESS: float = 6.0
	UiStyle.write(self, _caption, Vector2.ZERO, size.x - 70.0, 18)
	UiStyle.write(
		self, str(roundi(_score * _share)), Vector2(size.x - 70.0, 0.0), 70.0, 18, UiStyle.TEXT,
		UiStyle.Weight.STRONG, HORIZONTAL_ALIGNMENT_RIGHT
	)
	var track: Rect2 = Rect2(0.0, 32.0, size.x, THICKNESS)
	draw_style_box(UiStyle.flat(Color(1.0, 1.0, 1.0, 0.12), 3), track)
	var length: float = size.x * _score * _share / 100.0
	if length > THICKNESS:
		draw_style_box(UiStyle.flat(color_of(_score), 3), Rect2(track.position, Vector2(length, THICKNESS)))
