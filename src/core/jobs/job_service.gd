extends Node
## Autoload [code]Jobs[/code]: verteilt Rechenarbeit auf Threads und führt die
## Ergebnisse mit festem Zeitbudget pro Bild im Hauptthread zusammen.
##
## Grundlage für ruckelfreies World-Streaming: [code]work[/code] berechnet Daten im
## Hintergrund (kein Zugriff auf den Szenenbaum), [code]finish[/code] erhält das
## Ergebnis im Hauptthread und darf Nodes erzeugen.

## Zeitbudget für [code]finish[/code]-Aufrufe im laufenden Spiel.
const DEFAULT_BUDGET_USEC: int = 2000
## Großzügiges Budget, solange der Ladebildschirm sichtbar ist.
const LOADING_BUDGET_USEC: int = 12000

const _POLL_USEC: int = 250
## Gleichzeitige Aufträge beim Weltaufbau. Gemessen: Mit mehr als sechs Threads
## bremsen sich Kachelaufträge über gemeinsam gelesene Daten gegenseitig aus.
const LOADING_THREADS: int = 6
## Während der Fahrt weniger, weil dieselben Sperren auch den Hauptthread aufhalten.
const STREAMING_THREADS: int = 2

var frame_budget_usec: int = DEFAULT_BUDGET_USEC

var _uses_all_cores: bool = false
var _waiting: Array[BackgroundJob] = []
var _running: Array[BackgroundJob] = []
var _ready_jobs: Array[BackgroundJob] = []
var _needs_sorting: bool = false
var _ready_changed: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	var deadline: int = Time.get_ticks_usec() + frame_budget_usec
	while true:
		_collect_finished_work()
		_start_waiting()
		_complete_ready(deadline)
		# Hinter dem Ladebildschirm wird das Zeitbudget ausgeschöpft, sonst bekämen
		# die Threads nur einmal pro Bild Nachschub.
		if frame_budget_usec < LOADING_BUDGET_USEC or _running.is_empty():
			break
		if Time.get_ticks_usec() + _POLL_USEC >= deadline:
			break
		OS.delay_usec(_POLL_USEC)


func _exit_tree() -> void:
	_waiting.clear()
	for job: BackgroundJob in _running:
		# Entsteht im Auftrag gerade ein Netz, wartet er auf den Hauptthread; ein bloßes join() bliebe
		# dann für immer stehen.
		while not job.is_work_done():
			RenderingServer.force_sync()
			OS.delay_usec(_POLL_USEC)
		job.join()
	_running.clear()
	_ready_jobs.clear()


## Reiht einen Auftrag ein. Kleinere [param priority] kommt zuerst an die Reihe.
func submit(work: Callable, finish: Callable, priority: float = 0.0) -> BackgroundJob:
	var job: BackgroundJob = BackgroundJob.new(work, finish, priority)
	_waiting.append(job)
	_needs_sorting = true
	return job


## Unabhängige Rechenaufträge (Texturen) dürfen alle Kerne nutzen.
func use_all_cores(enabled: bool) -> void:
	_uses_all_cores = enabled


func _thread_limit() -> int:
	if _uses_all_cores:
		return maxi(1, OS.get_processor_count() - 2)
	return LOADING_THREADS if frame_budget_usec >= LOADING_BUDGET_USEC else STREAMING_THREADS


## Nach einer Änderung von [member BackgroundJob.priority] aufrufen.
func resort() -> void:
	_needs_sorting = true


func pending_count() -> int:
	return _waiting.size() + _running.size() + _ready_jobs.size()


func _collect_finished_work() -> void:
	for index: int in range(_running.size() - 1, -1, -1):
		var job: BackgroundJob = _running[index]
		if not job.is_work_done():
			continue
		job.join()
		_running.remove_at(index)
		if job.state == BackgroundJob.State.READY:
			_ready_jobs.append(job)
			_ready_changed = true


func _start_waiting() -> void:
	if _needs_sorting:
		# Absteigend sortiert, damit pop_back() den dringendsten Auftrag in O(1) liefert.
		_waiting.sort_custom(_is_less_urgent)
		_needs_sorting = false
		_ready_changed = true
	if _ready_changed:
		_ready_jobs.sort_custom(_is_less_urgent)
		_ready_changed = false
	var limit: int = _thread_limit()
	while _running.size() < limit and not _waiting.is_empty():
		var job: BackgroundJob = _waiting.pop_back()
		if job.state == BackgroundJob.State.CANCELLED:
			continue
		job.start()
		_running.append(job)


func _complete_ready(deadline: int) -> void:
	while not _ready_jobs.is_empty():
		var job: BackgroundJob = _ready_jobs.pop_back()
		if job.state == BackgroundJob.State.CANCELLED:
			continue
		job.complete()
		if Time.get_ticks_usec() >= deadline:
			break


func _is_less_urgent(a: BackgroundJob, b: BackgroundJob) -> bool:
	return a.priority > b.priority
