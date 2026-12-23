class_name BackgroundJob
extends RefCounted
## Ein Auftrag für den Autoload [code]Jobs[/code].

enum State { WAITING, RUNNING, READY, FINISHED, CANCELLED }

var state: State = State.WAITING
## Kleinere Werte werden zuerst bearbeitet (z. B. die Entfernung zur Kamera).
var priority: float = 0.0
var result: Variant

var _work: Callable
var _finish: Callable
var _task_id: int = -1


func _init(work: Callable, finish: Callable, p_priority: float) -> void:
	_work = work
	_finish = finish
	priority = p_priority


## Bricht den Auftrag ab. Bereits laufende Arbeit endet noch, ihr Ergebnis wird verworfen.
func cancel() -> void:
	if state != State.FINISHED:
		state = State.CANCELLED


func start() -> void:
	state = State.RUNNING
	_task_id = WorkerThreadPool.add_task(_run, false, "BackgroundJob")


func is_work_done() -> bool:
	return WorkerThreadPool.is_task_completed(_task_id)


## Gibt die Thread-Ressourcen frei. Muss für jeden gestarteten Auftrag erfolgen.
func join() -> void:
	WorkerThreadPool.wait_for_task_completion(_task_id)
	if state == State.RUNNING:
		state = State.READY


func complete() -> void:
	state = State.FINISHED
	if _finish.is_valid():
		_finish.call(result)
	result = null


func _run() -> void:
	result = _work.call()
