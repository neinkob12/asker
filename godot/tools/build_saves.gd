extends SceneTree
## Baut die mitgelieferten Testspielstände (Auftrag 56) in `data/saves/` neu; die Stände selbst stehen in `saves_builder.gd`.
##   godot --headless --path godot --script res://tools/build_saves.gd [-- --nur=rheinufer,verfolgung]
## Danach die Bilder der Ladeseite (braucht ein Fenster), `--gross` legt sie zusätzlich in voller Größe ab:
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##     --resolution 960x540 --script res://tools/build_saves.gd -- --bilder [--gross=/abs/ordner] [--nur=…]
## Bilder des Hauptmenüs aus allen Kamerafahrten: `--menue=/abs/ordner` statt `--bilder`.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var body := load("res://tools/saves_builder.gd") as GDScript
	if body == null or not body.can_instantiate():
		quit(1)
		return
	var b: Node = body.new()
	root.add_child(b)
	quit(await b.run())
