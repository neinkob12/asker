extends SceneTree
## Was kostet die Anzeige? Zeichenaufrufe und Zeit ohne die Stadt (Auftrag 56, Strang hud); Zeiten nur auf demselben Rechner vergleichen.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path godot --rendering-driver vulkan --resolution 1920x1080 --script res://tools/perf_hud.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var c: Node = (load("res://tools/perf_hud_body.gd") as GDScript).new()
	root.add_child(c)
	await c.run()
	quit(0)
