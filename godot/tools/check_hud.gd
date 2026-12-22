extends SceneTree
## Prüft die Anzeige (Auftrag 56, Strang hud) ohne die Stadt; was genau, steht in `hud_checks.gd`.
##   timeout 280 godot --headless --path godot --script res://tools/check_hud.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var c: Node = (load("res://tools/hud_checks.gd") as GDScript).new()
	root.add_child(c)
	var bad: int = await c.run()
	c.queue_free()
	await process_frame
	quit(1 if bad > 0 else 0)
