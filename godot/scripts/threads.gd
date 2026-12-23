class_name Threads
extends RefCounted
## Auf eine Aufgabe des WorkerThreadPool warten, ohne sich festzufahren (Auftrag 66).
##
## Aufgaben mit niedriger Priorität laufen nacheinander. Baut gerade eine davon Netze oder Texturen (`ShopRoom`), braucht sie den Hauptthread, denn der
## arbeitet die Aufträge an den RenderingServer ab. Wartet der Hauptthread solange mit `wait_for_task_completion` auf irgendeine andere Aufgabe, die
## dahinter in der Schlange steht, warten beide ewig: Das Spiel friert ein. Deshalb wartet der Hauptthread immer hierüber.


static func join(task: int) -> void:
	while not WorkerThreadPool.is_task_completed(task):
		RenderingServer.force_sync()
		OS.delay_usec(200)
	WorkerThreadPool.wait_for_task_completion(task)
