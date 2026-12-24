class_name PlotLayer
extends TileLayer
## Gärten, Zufahrten, Zäune und Hecken einer Kachel.

## Teilstücke je Achse, in denen Heckenzweige ein- und ausgeblendet werden.
const _SPRIG_PARTS: int = 8

var _world: WorldData
var _index: WorldIndex
var _plots: PlotIndex
var _materials: WorldMaterials


func _init(
	world: WorldData, index: WorldIndex, plots: PlotIndex, materials: WorldMaterials,
	p_radius: float
) -> void:
	_world = world
	_index = index
	_plots = plots
	_materials = materials
	radius = p_radius
	priority_factor = 1.1


func build(tile: Vector2i) -> Variant:
	var plots: Array[Plot] = _plots.of(tile)
	var hedges: Array[Plot.Border] = _mapped_hedges(tile)
	if plots.is_empty() and hedges.is_empty():
		return null
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var canvas: PlotCanvas = PlotCanvas.new(Vector3(corner.x, 0.0, corner.y))
	var ground: GroundLevel = _index.ground_level(tile)
	for plot: Plot in plots:
		_draw(plot, canvas, ground)
	for hedge: Plot.Border in hedges:
		HedgeMesher.plant(canvas, ground, hedge)
	return _finish(canvas)


## Geschnittene Hecken aus der Karte, etwa um Friedhöfe.
func _mapped_hedges(tile: Vector2i) -> Array[Plot.Border]:
	var result: Array[Plot.Border] = []
	for entry: Array in WorldIndex.items(_index.lines, tile):
		var line: LinearFeature = entry[0]
		var step: int = entry[1]
		if line.kind != WorldTypes.LineKind.HEDGE or not _index.is_trimmed(line):
			continue
		var border: Plot.Border = Plot.Border.new()
		border.from = Vector2(line.points[step].x, line.points[step].z)
		border.to = Vector2(line.points[step + 1].x, line.points[step + 1].z)
		border.kind = Plot.Fence.HEDGE
		border.look = absi(hash(line.points[0]))
		border.height = 1.25 + (border.look % 7) * 0.09
		if border.from.distance_to(border.to) > 0.3:
			result.append(border)
	return result


func _draw(plot: Plot, canvas: PlotCanvas, ground: GroundLevel) -> void:
	var paving: PavingMesher = PavingMesher.new(canvas, ground)
	for patch: Plot.Patch in plot.patches:
		paving.add(patch)
	var fences: FenceMesher = FenceMesher.new(canvas, ground)
	fences.match_house(
		BuildingStyle.create(plot.house, _index.centrality(plot.house.footprint[0]))
	)
	for border: Plot.Border in plot.borders:
		fences.add_border(border)
	for gate: Plot.Gate in plot.gates:
		fences.add_gate(gate)
	for item: Plot.Item in plot.items:
		# Gartenmöbel stehen auf der Terrasse.
		var lift: float = 0.06 if item.thing == Plot.Thing.TABLE else 0.0
		canvas.place(PlotKit.item(item.thing, item.look), Transform3D(
			Basis(Vector3.UP, item.turn), ground.at(item.place) + Vector3.UP * lift
		), Color.WHITE)


## Befahrbare Flächen der Kachel als Dreiecke für die Kollision.
func paving_faces(tile: Vector2i) -> PackedVector3Array:
	var plots: Array[Plot] = _plots.of(tile)
	var faces: PackedVector3Array = []
	if plots.is_empty():
		return faces
	var corner: Vector2 = WorldStreamer.tile_rect(tile).position
	var canvas: PlotCanvas = PlotCanvas.new(Vector3(corner.x, 0.0, corner.y))
	var paving: PavingMesher = PavingMesher.new(canvas, _index.ground_level(tile))
	for plot: Plot in plots:
		for patch: Plot.Patch in plot.patches:
			paving.add(patch)
	for surface: SurfaceBuilder in canvas.paving:
		faces.append_array(surface.faces())
	return faces


## Zäune, Hecken und Mauern als einfache Wände, relativ zur Kachelecke.
func add_obstacles(target: SurfaceBuilder, tile: Vector2i) -> void:
	var origin: Vector2 = WorldStreamer.tile_rect(tile).position
	for plot: Plot in _plots.of(tile):
		for border: Plot.Border in plot.borders:
			_add_wall(target, border.from, border.to, border.height, origin)
		for gate: Plot.Gate in plot.gates:
			_add_wall(target, gate.from, gate.to, gate.height, origin)
	for hedge: Plot.Border in _mapped_hedges(tile):
		_add_wall(target, hedge.from, hedge.to, hedge.height, origin)


func _add_wall(
	target: SurfaceBuilder, from: Vector2, to: Vector2, height: float, origin: Vector2
) -> void:
	# Reicht unter das Gelände, damit an Hängen keine Lücke bleibt.
	const DEPTH: float = 0.6
	var a: Vector3 = Vector3(from.x - origin.x, _world.surface_height_at(from), from.y - origin.y)
	var b: Vector3 = Vector3(to.x - origin.x, _world.surface_height_at(to), to.y - origin.y)
	target.add_quad(
		a + Vector3.UP * height, b + Vector3.UP * height, b + Vector3.DOWN * DEPTH,
		a + Vector3.DOWN * DEPTH, Rect2()
	)


## Hintergrundteil: Mesh der Kachel, Bauteile und die nahen Heckenzweige nach Teilstücken.
func _finish(canvas: PlotCanvas) -> Array:
	var buffers: Dictionary[int, PackedFloat32Array] = canvas.parts.buffers
	var sprigs: Dictionary[Vector3i, PackedFloat32Array] = {}
	for part: int in buffers:
		if PlotKit.is_sprig(part):
			_split(sprigs, part, buffers[part])
	var instances: Array[MultiMesh] = canvas.parts.to_multimeshes(
		_materials.plots.kit().meshes, func(part: int) -> bool: return not PlotKit.is_sprig(part)
	)
	return [canvas.to_mesh(_materials), instances, sprigs]


static func _split(
	target: Dictionary[Vector3i, PackedFloat32Array], part: int, buffer: PackedFloat32Array
) -> void:
	const CELL: float = WorldStreamer.TILE_SIZE / _SPRIG_PARTS
	for at: int in range(0, buffer.size(), PartBatches.STRIDE):
		var key: Vector3i = Vector3i(
			clampi(floori(buffer[at + 3] / CELL), 0, _SPRIG_PARTS - 1),
			clampi(floori(buffer[at + 11] / CELL), 0, _SPRIG_PARTS - 1), part
		)
		if not target.has(key):
			target[key] = PackedFloat32Array()
		target[key].append_array(buffer.slice(at, at + PartBatches.STRIDE))


func instantiate(data: Variant) -> Node3D:
	var content: Array = data
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = content[0]
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	PartBatches.add_nodes(node, content[1] as Array[MultiMesh])
	var kit: PlotKit = _materials.plots.kit()
	var sprigs: Dictionary[Vector3i, PackedFloat32Array] = content[2]
	node.add_child(NearInstances.new(
		sprigs, _SPRIG_PARTS, true, func(part: int) -> Mesh: return kit.meshes[part],
		func() -> float: return PlotMaterials.SPRIG_RANGE
	))
	return node
