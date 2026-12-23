class_name SurfacePattern
extends RefCounted
## Regelmäßiges Verlegemuster (Pflaster, Ziegel, Dachpfannen) für ein [SurfaceRecipe].

enum Style { STONES, ROOF_TILES, RUBBLE }

var style: Style = Style.STONES
var columns: int = 1
## Gerade Zahl, damit der Halbversatz nahtlos kachelt.
var rows: int = 2
## Fugenbreite als Anteil der kleineren Steinkante.
var joint: float = 0.08
var height_weight: float = 0.8
var tint_weight: float = 0.5
## Fugen erhalten den Anfang des Farbverlaufs.
var dark_joints: bool = true


static func stones(p_columns: int, p_rows: int, p_joint: float, p_tint: float) -> SurfacePattern:
	var pattern: SurfacePattern = SurfacePattern.new()
	pattern.columns = p_columns
	pattern.rows = p_rows
	pattern.joint = p_joint
	pattern.tint_weight = p_tint
	return pattern


## Unregelmäßiges Schichtmauerwerk mit verschieden langen, gerundeten Steinen.
static func rubble(p_columns: int, p_rows: int, p_joint: float, p_tint: float) -> SurfacePattern:
	var pattern: SurfacePattern = stones(p_columns, p_rows, p_joint, p_tint)
	pattern.style = Style.RUBBLE
	return pattern


static func roof_tiles(p_columns: int, p_rows: int, p_tint: float) -> SurfacePattern:
	var pattern: SurfacePattern = SurfacePattern.new()
	pattern.style = Style.ROOF_TILES
	pattern.columns = p_columns
	pattern.rows = p_rows
	pattern.tint_weight = p_tint
	pattern.dark_joints = false
	return pattern


func fingerprint() -> Array:
	return [style, columns, rows, joint, height_weight, tint_weight, dark_joints]


func accumulate(size: int, height: PackedFloat32Array, tint: PackedFloat32Array) -> void:
	var cell_width: float = 1.0 / columns
	var cell_height: float = 1.0 / rows
	var joint_width: float = maxf(joint * minf(cell_width, cell_height), 0.0001)
	var shades: PackedFloat32Array = []
	for index: int in columns * rows:
		shades.append((hash(index * 7919 + 13) & 0xFFFF) / 65535.0)
	if style == Style.RUBBLE:
		_accumulate_rubble(size, height, tint)
		return
	for y: int in size:
		var v: float = (y + 0.5) / size * rows
		var row: int = int(v)
		var down: float = v - row
		for x: int in size:
			var u: float = (x + 0.5) / size * columns
			if style == Style.STONES:
				u += 0.5 * (row & 1)
			var column: int = int(u)
			var across: float = u - column
			var index: int = y * size + x
			var level: float
			if style == Style.STONES:
				var edge: float = minf(
					minf(across, 1.0 - across) * cell_width, minf(down, 1.0 - down) * cell_height
				)
				level = smoothstep(0.0, joint_width, edge)
			else:
				# Gewölbte Pfanne, die am unteren Ende über der nächsten Reihe liegt.
				level = 0.55 * absf(sin(PI * across)) + 0.45 * down
				level *= smoothstep(0.0, 0.08, 1.0 - down)
			height[index] += level * height_weight
			var shade: float = shades[row * columns + column % columns]
			tint[index] += shade * tint_weight * (level if dark_joints else 1.0)
			if dark_joints:
				tint[index] += level * 0.6


func _accumulate_rubble(
	size: int, height: PackedFloat32Array, tint: PackedFloat32Array
) -> void:
	# Kachelbares Zellmuster: je Zelle ein verschobener Mittelpunkt, Fuge an der
	# Mittelsenkrechten zum nächsten Nachbarn.
	var centers: PackedVector2Array = []
	var shades: PackedFloat32Array = []
	for index: int in columns * rows:
		var noise: int = hash(index * 6151 + 29)
		centers.append(Vector2(
			0.5 + ((noise & 0xFF) / 255.0 - 0.5) * 0.7,
			0.5 + (((noise >> 8) & 0xFF) / 255.0 - 0.5) * 0.55
		))
		shades.append(((noise >> 16) & 0xFF) / 255.0)
	for y: int in size:
		var v: float = (y + 0.5) / size * rows
		var row: int = int(v)
		for x: int in size:
			var u: float = (x + 0.5) / size * columns
			var column: int = int(u)
			var first: float = INF
			var second: float = INF
			var shade: float = 0.0
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var cell: int = posmod(row + dy, rows) * columns + posmod(column + dx, columns)
					var center: Vector2 = centers[cell]
					var distance: float = Vector2(
						column + dx + center.x - u, row + dy + center.y - v
					).length()
					if distance < first:
						second = first
						first = distance
						shade = shades[cell]
					elif distance < second:
						second = distance
			var level: float = smoothstep(0.0, joint, second - first)
			var index: int = y * size + x
			height[index] += level * height_weight
			tint[index] += shade * tint_weight * level + level * 0.6
