extends SceneTree
## Bedient Rad, Handy, große Karte und Menüs im laufenden Spiel mit echten Eingaben (Auftrag 56, Strang hud); was genau, steht in
## `ui_input_checks.gd`. Braucht ein Fenster (der Mausfang geht headless nicht); die 3D-Welt wird nur für Bilder gezeichnet.
##   VK_ICD_FILENAMES=… xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 1280x720 \
##       --script res://tools/check_ui_input.gd [-- --out=/abs/ordner] [--only=menue,stande,welt,rad,handy,karte,auto,tod,einsatz]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var body := load("res://tools/ui_input_checks.gd") as GDScript
	if body == null or not body.can_instantiate():
		quit(1)
		return
	var c: Node = body.new()
	root.add_child(c)
	var bad: int = await c.run()
	quit(1 if bad > 0 else 0)
