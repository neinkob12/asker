extends SceneTree
## Bild der Waffen-Anzeige (Auftrag 55, Strang „arms“): Auswahlleiste, Munitionsanzeige und Fadenkreuz auf einem dunklen Grund,
## ohne die Stadt. Dauert Sekunden. Braucht einen Bildschirm (im Container über xvfb und lavapipe):
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 1280x720 --script tools/shot_arms_hud.gd -- --bild=/abs/pfad.png
## Weitere Angaben: --waffe=pistol|revolver|shotgun|smg|bat|knife (gewählte Waffe), --ziel=1 (Fadenkreuz in der Mitte als Mess-Hilfe).


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback


func _run() -> void:
	var out := _arg("bild", "")
	var weapon := _arg("waffe", "shotgun")
	var bg := ColorRect.new()
	bg.color = Color(0.16, 0.18, 0.2)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 0
	layer.add_child(bg)
	root.add_child(layer)
	var hud = (load("res://scripts/crime/crime_hud.gd") as GDScript).new()      # nicht über den Klassennamen: sonst fehlen die Autoloads
	root.add_child(hud)
	hud.setup(null)
	hud.set_weapon_bar(WeaponDefs.ORDER.duplicate(), weapon, true)
	var def := WeaponDefs.get_def(weapon)
	var melee := not WeaponDefs.is_ranged(weapon)
	hud.set_ammo(true, String(def.get("name", weapon)), 4, 20, "", WeaponDefs.kind_name(WeaponDefs.ammo_kind_of(weapon)) if not melee else "", melee)
	var style := "dot" if melee else ("ring" if def.has("pellets") else "cross")
	hud.set_reticle(true, 0.4, style)
	for i in 8:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	if out == "":
		print("kein --bild angegeben")
	else:
		print("gespeichert: ", out, " ", img.save_png(out), " ", img.get_size())
	quit(0)
