class_name PoolWait
extends RefCounted
## Vom Hauptfaden aus auf einen Auftrag im Hintergrund warten, ohne sich festzufahren. **Nie `WorkerThreadPool.wait_for_task_completion`
## direkt rufen:** Aufträge mit niedriger Vorfahrt teilen sich wenige Plätze. Steht vor dem eigenen Auftrag einer, der Netze, Texturen oder
## Shader anlegt (ein Laden-Raum), braucht der den Hauptfaden, und wartet der einfach nur, wartet er ewig: Das Spiel fror beim Laden eines
## Spielstands an der Wohnung ein (Prüfung `check_car_spot`).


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
