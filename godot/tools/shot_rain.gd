extends SceneTree
## Regen-Vorschau und -Messung ohne die Stadt (Auftrag 56, Strang `tempo`): eine nasse Straße mit Gehweg, Hauswänden und vier Laternen.
## Speichert ein Bild und misst, was der Regen an Zeit kostet (Bilder mit und ohne Regen im Wechsel, damit Last auf dem Rechner
## beide gleich trifft). Lavapipe rechnet das Zeichnen auf der CPU: Die Zahlen gelten nur im Vergleich, nicht für eine Grafikkarte.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 960x540x24" godot --path godot --rendering-driver vulkan \
##       --resolution 960x540 --script tools/shot_rain.gd -- --bild=/abs/regen.png [--stunde=nacht|tag] [--staerke=1.0] [--messen=1]
## `--skript=res://…` nimmt ein anderes Regen-Skript (Vergleich mit einem alten Stand, gleiche Schnittstelle `setup`/`update`).

const Drops := preload("res://scripts/life/ambient/rain_fx.gd")


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var night := 1.0 if _arg("stunde", "nacht") == "nacht" else 0.0
	var rain := float(_arg("staerke", "1.0"))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.045, 0.09) if night > 0.5 else Color(0.42, 0.46, 0.52)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.4, 0.66) if night > 0.5 else Color(0.62, 0.62, 0.64)
	env.ambient_light_energy = 0.34 if night > 0.5 else 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.fog_enabled = true
	env.fog_density = 0.008
	env.fog_light_color = Color(0.07, 0.09, 0.16) if night > 0.5 else Color(0.5, 0.54, 0.6)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	_slab("asphalt", Vector3(9, 0.1, 70), Vector3(0, -0.05, -20))
	_slab("sidewalk", Vector3(5, 0.24, 70), Vector3(7, 0.0, -20))
	_slab("sidewalk", Vector3(5, 0.24, 70), Vector3(-7, 0.0, -20))
	for k in 5:
		for sx in [-1.0, 1.0]:
			var wall := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(6, 11 + k % 3, 11.6)
			wall.mesh = bm
			var m := StandardMaterial3D.new()
			m.albedo_color = [Color(0.55, 0.42, 0.33), Color(0.62, 0.58, 0.5), Color(0.4, 0.3, 0.28)][(k + int(sx + 1.0)) % 3]
			wall.material_override = m
			wall.position = Vector3(sx * 12.6, 5.5, 6.0 - k * 12.0)
			root.add_child(wall)
	var lamps: Array = []
	for k in 4:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.42)
		l.light_energy = 3.0 * night
		l.omni_range = 11.0
		l.position = Vector3(5.2 if k % 2 == 0 else -5.2, 4.6, -4.0 - k * 9.0)
		root.add_child(l)
		lamps.append(l)
		var glow := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.2, 2.2)
		glow.mesh = q
		glow.material_override = Mats.lamp_glow(true)
		glow.position = l.position
		root.add_child(glow)
	Mats.set_night(night)
	Mats.set_wetness(1.0)
	Mats.set_puddles(0.9, 1.0)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.position = Vector3(1.2, 1.7, 4.0)
	root.add_child(cam)
	cam.look_at(Vector3(0.5, 1.9, -10.0))
	cam.make_current()
	var path := _arg("skript", "")
	var fx: Node3D = (load(path) as GDScript).new() if path != "" else Drops.new()
	root.add_child(fx)
	fx.call("setup")
	var newer := path == ""
	var step := func(on: bool) -> void:
		if newer:
			fx.call("update", rain if on else 0.0, 0.35, cam.global_position, false, night, lamps, 0.05)
		else:
			fx.call("update", rain if on else 0.0, 0.35, cam.global_position, false)
	for i in 40:
		step.call(true)
		await process_frame
	var out := _arg("bild", "")
	if out != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out)
		print("Bild gespeichert: ", out)
	if _arg("messen", "0") == "1":
		var rid := root.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		# Drei Zustände im Wechsel: trocken, nass (nur Boden), nass mit fallendem Regen. Mitte (Median), Ausreißer zählen nicht.
		var got := [[[], [], []], [[], [], []], [[], [], []]]
		for block in 36:
			var kind := block % 3
			Mats.set_wetness(0.0 if kind == 0 else 1.0)
			Mats.set_puddles(0.0 if kind == 0 else 0.9, 0.0 if kind == 0 else 1.0)
			for i in 16:
				step.call(kind == 2)
				var c0 := _cpu()
				await process_frame
				if i < 4:
					continue
				got[0][kind].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				got[1][kind].append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
				got[2][kind].append(_cpu() - c0)
		for k in 3:
			for kind in 3:
				(got[k][kind] as Array).sort()
			var m := func(kind: int) -> float: return got[k][kind][(got[k][kind] as Array).size() / 2]
			print("%-24s trocken %7.2f ms   nass %7.2f ms (%+.2f)   mit Regen %7.2f ms (%+.2f)" % [["Zeichnen (Lavapipe)", "Renderer-CPU", "Rechenzeit aller Fäden"][k],
				m.call(0), m.call(1), m.call(1) - m.call(0), m.call(2), m.call(2) - m.call(1)])
	quit()


func _slab(kind: String, size: Vector3, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Mats.ground(kind)
	mi.position = pos
	root.add_child(mi)


func _cpu() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return 0.0
	var p := f.get_line().get_slice(") ", 1).split(" ")
	return (p[11].to_float() + p[12].to_float()) * 10.0
