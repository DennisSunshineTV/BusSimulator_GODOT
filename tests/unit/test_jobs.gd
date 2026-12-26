extends TestCase


func test_result_arrives_on_main_thread() -> void:
	var worker_threads: Array[int] = []
	var results: Array[int] = []
	Jobs.submit(
		func() -> int:
			worker_threads.append(OS.get_thread_caller_id())
			return 21 * 2,
		func(value: int) -> void:
			check_equal(OS.get_thread_caller_id(), OS.get_main_thread_id(), "finish-Thread")
			results.append(value)
	)
	await check_eventually(func() -> bool: return not results.is_empty(), 5.0, "Ergebnis")
	check_equal(results, [42] as Array[int], "Wert")
	check(worker_threads[0] != OS.get_main_thread_id(), "Arbeit läuft im Hintergrund")


func test_many_jobs_complete_exactly_once() -> void:
	var seen: Dictionary[int, int] = {}
	for index: int in 500:
		Jobs.submit(
			func() -> int: return index,
			func(value: int) -> void: seen[value] = seen.get(value, 0) + 1
		)
	await check_eventually(func() -> bool: return Jobs.pending_count() == 0, 10.0, "Alle fertig")
	check_equal(seen.size(), 500, "Jeder Auftrag lief")
	check(seen.values().all(func(times: int) -> bool: return times == 1), "Keiner doppelt")


func test_cancelled_job_never_finishes() -> void:
	var finished: Array[bool] = []
	var job: BackgroundJob = Jobs.submit(
		func() -> int:
			OS.delay_msec(30)
			return 0,
		func(_value: int) -> void: finished.append(true)
	)
	await get_tree().process_frame
	job.cancel()
	await check_eventually(func() -> bool: return Jobs.pending_count() == 0, 5.0, "Leere Liste")
	check(finished.is_empty(), "finish darf nicht laufen")
	check_equal(job.state, BackgroundJob.State.CANCELLED, "Zustand")


func test_finish_respects_frame_budget() -> void:
	var frames: Dictionary[int, int] = {}
	for _index: int in 12:
		Jobs.submit(
			func() -> int: return 0,
			func(_value: int) -> void:
				OS.delay_msec(3)
				var frame: int = Engine.get_process_frames()
				frames[frame] = frames.get(frame, 0) + 1
		)
	await check_eventually(func() -> bool: return Jobs.pending_count() == 0, 5.0, "Alle fertig")
	# Jeder Aufruf sprengt das Budget von 2 ms, also höchstens einer pro Bild.
	check_equal(frames.values().max(), 1, "Aufrufe pro Bild")


func test_priority_order() -> void:
	# Während der Fahrt laufen weniger Aufträge gleichzeitig, als hier gebraucht werden.
	Jobs.use_all_cores(true)
	var order: Array[float] = []
	var gate: Semaphore = Semaphore.new()
	var jobs: Array[BackgroundJob] = []
	for priority: float in [5.0, 1.0, 3.0] as Array[float]:
		jobs.append(Jobs.submit(
			func() -> float:
				gate.wait()
				return priority,
			func(value: float) -> void: order.append(value),
			priority
		))
	await check_eventually(
		func() -> bool:
			return jobs.all(
				func(job: BackgroundJob) -> bool: return job.state == BackgroundJob.State.RUNNING
			),
		5.0, "Alle gestartet"
	)
	# Alle gleichzeitig freigeben und ohne Bildwechsel abwarten: So liegen die
	# Ergebnisse unabhängig von der Rechnerlast im selben Bild vor.
	gate.post(jobs.size())
	for job: BackgroundJob in jobs:
		while not job.is_work_done():
			OS.delay_msec(1)
	await check_eventually(func() -> bool: return order.size() == 3, 5.0, "Alle fertig")
	check_equal(order, [1.0, 3.0, 5.0] as Array[float], "Reihenfolge")
	Jobs.use_all_cores(false)


## Beim Schließen des Spiels wartet der Hauptthread auf laufende Aufträge, die ihrerseits den Hauptthread
## brauchen, um ein Netz anzulegen. Bliebe das stehen, liefe dieser Test ins Zeitlimit.
func test_leaving_waits_for_running_jobs() -> void:
	var service: Node = (load("res://src/core/jobs/job_service.gd") as GDScript).new()
	add_child(service)
	var built: Array[int] = []
	service.call(&"submit",
		func() -> int:
			var box: Array = BoxMesh.new().get_mesh_arrays()
			for _index: int in 20:
				OS.delay_msec(2)
				ArrayMesh.new().add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box)
			built.append(20)
			return 20,
		func(_value: int) -> void: check(false, "finish darf nach dem Verlassen nicht laufen")
	)
	service.call(&"_process", 0.0)
	service.free()
	check_equal(built, [20] as Array[int], "Der laufende Auftrag endet geordnet")
