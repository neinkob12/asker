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
