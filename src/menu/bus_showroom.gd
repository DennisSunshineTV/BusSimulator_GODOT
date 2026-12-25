class_name BusShowroom
extends Node3D
## Die wählbaren Busse auf dem Betriebshof.
##
## Zuerst entsteht nur der gewählte Bus, damit das Menü schnell da ist. Die übrigen folgen einer
## nach dem anderen im Hintergrund; wer schneller wählt, sieht den vorigen Bus einen Moment länger.

var _environment: EnvironmentRig
var _models: Dictionary[BusSpec.Id, BusModel] = {}
var _job: BackgroundJob
var _wanted: BusSpec.Id
var _shown: BusModel
var _line: String = ""
var _destination: String = ""


## Stellt den Bus [param which] bereit; [param environment] hält Regen aus den Bussen fern.
func open(which: BusSpec.Id, environment: EnvironmentRig) -> void:
	_environment = environment
	_wanted = which
	await settle()


## Wartet, bis der gewählte Bus zu sehen ist.
func settle() -> void:
	while not is_settled():
		await get_tree().process_frame


func is_settled() -> bool:
	return _shown != null and _shown.spec.id == _wanted


## Zeigt einen Bus mit Linie und Ziel an der Anzeige.
func show_bus(which: BusSpec.Id, line: String, destination: String) -> void:
	_wanted = which
	_line = line
	_destination = destination
	_refresh()


## Länge des Busses, der gerade auf dem Hof steht.
func length() -> float:
	return _shown.spec.length


func _exit_tree() -> void:
	if _job != null:
		_job.cancel()


func _process(delta: float) -> void:
	if _job == null:
		var next: int = _next_missing()
		if next >= 0:
			_job = Jobs.submit(BusModel.draft.bind(next as BusSpec.Id), _add)
	if _shown != null:
		_shown.show_parked(delta)


## Zuerst der gewählte Bus, dann seine anderen Ausführungen, dann der Rest; -1, wenn alle dastehen.
func _next_missing() -> int:
	if _wanted not in _models:
		return _wanted
	var type: BusSpec.Id = _models[_wanted].spec.type
	var other: int = -1
	for spec: BusSpec in BusSpec.all():
		if spec.id in _models:
			continue
		if spec.type == type:
			return spec.id
		if other < 0:
			other = spec.id
	return other


func _add(sheet: BusModel.Blueprint) -> void:
	_job = null
	var model: BusModel = BusModel.create(sheet)
	_models[model.spec.id] = model
	model.visible = false
	add_child(model)
	# Der Bus steht mittig, damit die Kamera um ihn kreisen kann.
	model.position.z = -model.spec.length * 0.5
	model.preview()
	for index: int in model.bodies.size():
		var segment: BusSpec.Segment = model.spec.segments[index]
		var extent: float = segment.back - segment.front
		_environment.add_shelter(model.bodies[index], AABB(
			Vector3(-BusSpec.WIDTH * 0.5, 0.0, -extent * 0.5), Vector3(BusSpec.WIDTH, model.spec.height, extent)
		))
	_refresh()


func _refresh() -> void:
	if _wanted not in _models:
		return
	if _shown != null:
		_shown.visible = false
	_shown = _models[_wanted]
	_shown.visible = true
	_shown.show_route(_line, _destination)
