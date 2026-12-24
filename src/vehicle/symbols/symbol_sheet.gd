class_name SymbolSheet
extends RefCounted
## Bogen mit allen Schaltersymbolen und Piktogrammen. Er wird einmal gezeichnet und von allen
## Bussen geteilt; Schilder und Tasten zeigen nur Ausschnitte davon.

## Die ersten 48 Zeichen belegen ein Feld, danach folgen Schilder über vier Felder.
enum Symbol {
	LOW_BEAM, HIGH_BEAM, FOG_LIGHT, CABIN_LIGHT, READING_LIGHT, HAZARD, WIPER, WASHER,
	DEFROST, MIRROR_HEATER, FAN, HEATER, KNEEL, RAMP, DOORS, PARKING,
	STOP_BRAKE, HORN, MICROPHONE, START, DRIVE, NEUTRAL, REVERSE, TRACTION,
	RETARDER, MIRROR, BLIND, HANDSET, DOOR_1, DOOR_2, DOOR_3, DOOR_4,
	DOOR_5, WHEELCHAIR, PRAM, PRIORITY_SEAT, NO_SMOKING, NO_FOOD, CAMERA, EXIT,
	HAMMER, FIRST_AID, EXTINGUISHER, STOP, OPEN_DOOR, ELECTRIC, EMBLEM, TICKET,
	NO_TALKING, BREAK_GLASS, BOARD_FRONT, PLEASE_HOLD,
}

const CELL: int = 128
const COLUMNS: int = 8
const SIZE: Vector2i = Vector2i(1024, 1024)
const _FIRST_WIDE: int = Symbol.NO_TALKING
const _WIDE_COLUMNS: int = 4

static var _texture: ImageTexture


## Ausschnitt des Bogens in Bildpunkten.
static func cell(symbol: Symbol) -> Rect2:
	var index: int = symbol
	if index < _FIRST_WIDE:
		return Rect2(
			Vector2(index % COLUMNS, floori(index / float(COLUMNS))) * CELL, Vector2.ONE * CELL
		)
	var wide: int = index - _FIRST_WIDE
	var row: int = floori(_FIRST_WIDE / float(COLUMNS)) + floori(wide * 0.5)
	return Rect2(
		Vector2(wide % 2 * _WIDE_COLUMNS, row) * CELL, Vector2(_WIDE_COLUMNS, 1.0) * CELL
	)


## Klebt ein Zeichen der Höhe [param height] in die xy-Ebene von [param place]; sichtbar aus +z.
static func add(
	target: SurfaceBuilder, place: Transform3D, height: float, symbol: Symbol,
	color: Color = Color.WHITE
) -> void:
	var source: Rect2 = cell(symbol)
	var half: Vector2 = Vector2(source.size.aspect(), 1.0) * height * 0.5
	target.add_quad(
		place * Vector3(-half.x, half.y, 0.0), place * Vector3(half.x, half.y, 0.0),
		place * Vector3(half.x, -half.y, 0.0), place * Vector3(-half.x, -half.y, 0.0),
		Rect2(source.position / Vector2(SIZE), source.size / Vector2(SIZE)), color
	)


## Der gezeichnete Bogen; das Bild erscheint ein Bild nach der ersten Anfrage.
static func texture() -> Texture2D:
	if _texture == null:
		var blank: Image = Image.create_empty(4, 4, true, Image.FORMAT_RGBA8)
		blank.fill(Color(1.0, 1.0, 1.0, 0.0))
		blank.generate_mipmaps()
		_texture = ImageTexture.create_from_image(blank)
		if DisplayServer.get_name() != "headless":
			_paint.call_deferred()
	return _texture


static func _paint() -> void:
	var view: SubViewport = SubViewport.new()
	view.name = "Symbolbogen"
	view.size = SIZE
	view.disable_3d = true
	view.transparent_bg = true
	view.msaa_2d = Viewport.MSAA_8X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.add_child(SymbolPainter.new())
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	await RenderingServer.frame_post_draw
	var image: Image = view.get_texture().get_image()
	view.queue_free()
	# Farbe in die durchsichtigen Ränder ziehen, sonst werden Zeichen aus der Ferne grau.
	image.fix_alpha_edges()
	image.generate_mipmaps()
	_texture.set_image(image)
