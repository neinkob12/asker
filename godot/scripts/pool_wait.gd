class_name PoolWait
extends RefCounted
## Vom Hauptfaden aus auf einen Auftrag im Hintergrund warten, ohne sich festzufahren. **Nie `WorkerThreadPool.wait_for_task_completion`
## direkt rufen:** Aufträge mit niedriger Vorfahrt teilen sich wenige Plätze. Steht vor dem eigenen Auftrag einer, der Netze, Texturen oder
## Shader anlegt (ein Laden-Raum), braucht der den Hauptfaden, und wartet der einfach nur, wartet er ewig: Das Spiel fror beim Laden eines
## Spielstands an der Wohnung ein (Prüfung `check_car_spot`).


## Aufträge, die Netze, Texturen oder Materialien anlegen und dabei den Hauptfaden brauchen. Wer so einen startet, nimmt `add`.
static var _open: Array = []


static func add(job: Callable, what: String) -> int:
	_open = _open.filter(func(m: Array) -> bool: return not m[0])
	var mark := [false]
	_open.append(mark)
	return WorkerThreadPool.add_task(func() -> void:
		job.call()
		mark[0] = true, false, what)


## Wartet, bis keiner dieser Aufträge mehr läuft: vor Aufrufen, bei denen die Engine selbst auf den Hilfsfaden wartet (Güte der Schatten, sie
## baut alle Shader neu). Entstand dabei gerade ein Laden, wartete der auf den Hauptfaden und der auf ihn: Das Bild blieb für immer stehen
## (Auftrag 67, gefunden beim Wechsel der Grafikstufe am Platz).
static func quiet() -> void:
	for m: Array in _open:
		while not m[0]:
			RenderingServer.force_sync()
			OS.delay_usec(200)
	_open.clear()


static func done(task: int) -> void:
	while not WorkerThreadPool.is_task_completed(task):
		RenderingServer.force_sync()
		OS.delay_usec(200)
	WorkerThreadPool.wait_for_task_completion(task)


## Beim Löschen eines zählenden Objekts (`NOTIFICATION_PREDELETE`), das selbst einen Auftrag laufen hat. Lässt der Hauptfaden es los, während der
## Auftrag noch rechnet, hält ihn nur noch der Hilfsfaden, und gelöscht wird es dort, am Ende seines eigenen Auftrags. Wartete es dann auf sich
## selbst, bliebe der Hilfsfaden für immer stehen. In dem Fall räumt der Hauptfaden den Auftrag später ab.
static func on_delete(task: int) -> void:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		done(task)
	else:
		done.call_deferred(task)
