extends SceneTree
## Bilder der Anzeige über einem gespeicherten Spielbild, ohne die Stadt (Auftrag 56, Strang hud). Dauert je Bild Sekunden.
##   VK_ICD_FILENAMES=… xvfb-run -a -s "-screen 0 1920x1080x24" godot --path godot --rendering-driver vulkan --resolution 1920x1080 --fixed-fps 30 \
##       --script tools/shot_hud.gd -- --out=/abs/ordner --bg=/abs/spielbild.png --states=ruhe,waffe,rad [--name=nacht_]
## Ohne `--states` kommen alle Zustände (Liste: `STATES` in tools/hud_fixture.gd). Ohne `--bg` ein grauer Grund.


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _run() -> void:
	var fx: Node = (load("res://tools/hud_fixture.gd") as GDScript).new()
	root.add_child(fx)
	var tex: Texture2D = null
	if _arg("bg") != "":
		tex = ImageTexture.create_from_image(Image.load_from_file(_arg("bg")))
	else:
		var img := Image.create(16, 9, false, Image.FORMAT_RGB8)
		img.fill(Color(0.35, 0.36, 0.38))
		tex = ImageTexture.create_from_image(img)
	fx.build(tex)
	var out := _arg("out", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	var states: Array = Array(_arg("states").split(",", false)) if _arg("states") != "" else fx.STATES
	for s in states:
		await fx.apply(String(s))
		var img := root.get_texture().get_image()
		print(s, " ", img.save_png("%s/%s%s.png" % [out, _arg("name"), s]))
	fx.wheel.close(false)
	quit(0)
