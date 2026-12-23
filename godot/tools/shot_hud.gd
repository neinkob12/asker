extends SceneTree
## Bilder der Anzeige über einem gespeicherten Spielbild, ohne die Stadt (Auftrag 56, Strang hud). Dauert je Bild Sekunden.
##   VK_ICD_FILENAMES=… xvfb-run -a -s "-screen 0 1920x1080x24" godot --path godot --rendering-driver vulkan --resolution 1920x1080 --fixed-fps 30 \
##       --script tools/shot_hud.gd -- --out=/abs/ordner --bg=/abs/spielbild.png --states=ruhe,waffe,rad [--name=nacht_]
## `--farben=A,B,D` und `--formen=1,2` machen jeden Zustand in jeder Farbwelt und jeder Form des Rads (`<Farbe><Form>_<Zustand>.png`).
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
	var look := load("res://scripts/ui/ui_look.gd") as GDScript
	var many := _arg("farben") != "" or _arg("formen") != ""
	for pal: String in _arg("farben", "0").split(","):
		look.switch_palette(self, UiPalettes.find(pal))
		for form: String in _arg("formen", "1").split(","):
			WheelView.form_id = WheelForm.find(form)
			for s in states:
				await fx.apply(String(s))
				var img := root.get_texture().get_image()
				print(s, " ", img.save_png("%s/%s%s%s.png" % [out, _arg("name"), pal + form + "_" if many else "", s]))
	fx.wheel.close(false)
	quit(0)
