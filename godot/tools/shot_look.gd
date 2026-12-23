extends SceneTree
## Bilder der Farbwelten und Rad-Formen aus dem laufenden Spiel: dieselbe Szene in jeder Farbe. Rumpf in `shot_look_body.gd`.
##   VK_ICD_FILENAMES=… xvfb-run -a -s "-screen 0 1600x900x24" godot --path godot --rendering-driver vulkan --resolution 1600x900 \
##       --script res://tools/shot_look.gd -- --out=/abs/ordner --zeit=tag|nacht|regen [--farben=0,A,B,C,D,E] [--formen=1,2,3]
##       [--nur=spiel,rad,pause,handy,auto,karte] [--stufe=hoch]
## Die Straße wird je Szene einmal gezeichnet (ohne Grafikkarte Minuten) und als `welt_*.png` abgelegt; liegt sie schon da, wird sie
## wiederverwendet. Die Anzeige darüber zeichnet das Spiel selbst, live umgeschaltet wie im Pausenmenü.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var c: Node = (load("res://tools/shot_look_body.gd") as GDScript).new()
	root.add_child(c)
	await c.run()
	OS.kill(OS.get_process_id())            # `quit()` bleibt mit dem Software-Treiber beim Aufräumen hängen
