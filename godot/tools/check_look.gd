extends SceneTree
## Prüft die Farben der Oberfläche und das Auswahlrad ohne die Stadt; was genau, steht in `look_checks.gd`. Dauert unter einer Minute.
##   godot --headless --path godot --script res://tools/check_look.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var c: Node = (load("res://tools/look_checks.gd") as GDScript).new()
	root.add_child(c)
	var bad: int = await c.run()
	c.queue_free()
	await process_frame
	quit(1 if bad > 0 else 0)
