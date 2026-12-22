extends SceneTree
## Bilder der Gegenstände (Auftrag 58): Waffen, Bierflasche, Handy, Ware, Geld und Wurfdinge, nah und in der Hand, bei Tag, Nacht und Regen,
## alt oder neu vom selben Punkt.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 1280x720 --script res://tools/shot_items.gd -- --ordner=/abs/ordner [--alt] [--welt] [--zeit=tag,nacht,regen] \
##     [--nur=nah_flasche,hand_pistole,boden] [--stufe=niedrig]
## Ohne `--welt` steht alles vor einem gestellten Hintergrund (wenige Sekunden je Bild), mit `--welt` auf dem Chlodwigplatz.

const TIMES := {"tag": 13.0, "nacht": 23.0, "regen": 14.0, "nachtregen": 22.5}
## Nahaufnahmen: Drehung des Gegenstands (Grad), Mitte (m), Abstand (m)
const NEAR := {
	"pistole": [Vector3(8, 62, 0), Vector3(0, 0.03, -0.02), 0.42],
	"pistole2": [Vector3(22, -118, 0), Vector3(0, 0.03, -0.02), 0.42],
	"messer": [Vector3(38, 78, 8), Vector3(0, 0.1, 0), 0.6],
	"flasche": [Vector3(6, 20, 0), Vector3(0, 0.13, 0), 0.62],
	"flasche2": [Vector3(20, 200, 24), Vector3(0, 0.13, 0), 0.62],
	"handy": [Vector3(4, 24, 3), Vector3(0, 0, 0), 0.44],
	"handy2": [Vector3(6, 205, -4), Vector3(0, 0, 0), 0.44],
	"tuete": [Vector3(8, 18, 4), Vector3(0, 0, 0), 0.2],
	"tuete_harz": [Vector3(8, 18, 4), Vector3(0, 0, 0), 0.2],
	"tuete_mische": [Vector3(8, 18, 4), Vector3(0, 0, 0), 0.2],
}
const NEAR_MORE := {
	"revolver": [Vector3(8, 62, 0), Vector3(0, 0.04, -0.07), 0.5],
	"revolver2": [Vector3(20, -120, 0), Vector3(0, 0.04, -0.07), 0.5],
	"flinte": [Vector3(10, 68, 0), Vector3(0, 0.03, -0.18), 1.75],
	"flinte2": [Vector3(20, -112, 0), Vector3(0, 0.03, -0.0), 0.95],
	"mp": [Vector3(10, 64, 0), Vector3(0, 0.02, -0.12), 0.85],
	"mp2": [Vector3(20, -118, 0), Vector3(0, 0.02, -0.12), 0.85],
	"schlaeger": [Vector3(10, 30, 62), Vector3(0, 0.3, 0), 1.7],
	"brechstange": [Vector3(10, 62, 0), Vector3(0, 0.16, -0.03), 1.25],
	"latte": [Vector3(10, 30, 62), Vector3(0, 0.36, 0), 1.9],
	"latte2": [Vector3(10, 35, 62), Vector3(0, 0.7, 0), 0.75],
	"scherbe": [Vector3(14, 20, -30), Vector3(0, 0.05, 0), 0.62],
	"schlagring": [Vector3(20, 25, 0), Vector3(0.012, 0, 0), 0.3],
	"stein": [Vector3(20, 20, 0), Vector3(0, 0.05, 0), 0.36],
	"dose": [Vector3(16, 20, 6), Vector3(0, 0.06, 0), 0.36],
	"dose2": [Vector3(38, 150, 0), Vector3(0, 0.06, 0), 0.36],
	"ziegel": [Vector3(26, 28, 0), Vector3(0, 0.03, 0), 0.56],
	"kasten": [Vector3(24, 24, 0), Vector3(0, 0.14, 0), 1.25],
	"geldstapel": [Vector3(34, 18, 0), Vector3(0, 0.0, 0), 0.75],
	"tasche": [Vector3(18, 24, 0), Vector3(0, 0.17, 0), 1.5],
	"boerse": [Vector3(48, 18, 0), Vector3(0, 0, 0), 0.34],
	"huelse": [Vector3(20, 20, 50), Vector3(0, 0, 0), 0.06],
	"geldhand": [Vector3(6, 24, 4), Vector3(0, 0, 0), 0.32],
	"joint": [Vector3(14, 64, 0), Vector3(0, 0, 0), 0.24],
}
const HAND := ["pistole", "zielen", "messer", "flasche", "handy", "tuete"]
const HAND_MORE := ["revolver", "flinte", "mp", "mpziel", "schlaeger", "brechstange", "latte", "scherbe", "schlagring", "dose", "stein", "ziegel", "geld", "joint"]
const WEAPON_OF := {"revolver": "revolver", "flinte": "shotgun", "mp": "smg", "mpziel": "smg", "schlaeger": "bat", "brechstange": "crowbar", "latte": "plank", "scherbe": "broken_bottle",
		"schlagring": "knuckles"}
const SPOT := [Vector3(-6.5, 1.7, 23.0), Vector3(-13.0, 1.2, -20.0)]

var _opts := {}
var _env: Environment
var _sun: DirectionalLight3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		_opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var dir := String(_opts.get("ordner", "/tmp"))
	DirAccess.make_dir_recursive_absolute(dir)
	ItemLook.on = not _opts.has("alt")
	var world: Node = await _load_world() if _opts.has("welt") else _stage()
	var cam := Camera3D.new()
	cam.near = 0.03
	cam.far = 1200.0
	(world if world != null else root).add_child(cam)
	cam.make_current()
	cam.look_at_from_position(SPOT[0], SPOT[1])
	var hands := Hands.new()
	cam.add_child(hands)
	hands.visible = false
	var only := String(_opts.get("nur", "")).split(",", false)
	var times := String(_opts.get("zeit", "tag")).split(",", false)
	var shots: Array[String] = []
	for k: String in NEAR:
		shots.append("nah_" + k)
	for k: String in HAND:
		shots.append("hand_" + k)
	shots.append("boden")
	for k: String in NEAR_MORE:
		shots.append("nah_" + k)
	for k: String in HAND_MORE:
		shots.append("hand_" + k)
	shots.append_array(["boden2", "boden3"] as Array[String])
	if _opts.has("neue"):                    # nur die zweite Runde
		shots = shots.slice(NEAR.size() + HAND.size() + 1)
	for t in times:
		if world != null:
			await _world_time(world, t)
		else:
			_stage_time(t)
		for id in shots:
			if not only.is_empty() and not only.has(id):
				continue
			var holder := Node3D.new()
			cam.add_child(holder)
			hands.visible = false
			cam.fov = 78.0
			cam.look_at_from_position(SPOT[0], SPOT[1])
			var kind := id.get_slice("_", 0)
			if kind == "nah":
				var spec: Array = NEAR.get(id.trim_prefix("nah_"), NEAR_MORE.get(id.trim_prefix("nah_")))
				var item := _item(id.trim_prefix("nah_").trim_suffix("2"))
				cam.fov = 28.0
				holder.position = Vector3(0, 0, -float(spec[2]))
				holder.rotation_degrees = spec[0]
				item.position = -(spec[1] as Vector3)
				holder.add_child(item)
			elif kind == "hand":
				hands.visible = true
				_pose(hands, id.trim_prefix("hand_"))
			else:
				_ground(holder, cam, id)
			for i in (3 if world != null else 6):
				await process_frame
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [dir, id, t])
			print("Bild %s_%s" % [id, t], "  Aufrufe %d  Dreiecke %d  Texturen %.1f MB" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
			holder.free()
			hands.stop_carry()
	print("fertig")
	OS.kill(OS.get_process_id())            # `quit()` bleibt mit dem Software-Treiber beim Aufräumen hängen


func _item(kind: String) -> Node3D:
	if WEAPON_OF.has(kind):
		return WeaponModels.build(WEAPON_OF[kind])
	match kind:
		"stein", "dose", "ziegel":
			var wrap := Node3D.new()
			wrap.add_child(load("res://scripts/actions/throwable.gd").view_of({"stein": "stone", "dose": "can"}.get(kind, "brick")))
			return wrap
		"kasten":
			return ItemView.create("kasten", BeerCrate.mesh(), null, true)
		"tasche":
			return load("res://scripts/deal/deal_system.gd")._bag_view()
		"geldstapel", "boerse":
			var box := BoxMesh.new()
			box.size = Vector3(0.34, 0.06, 0.16) if kind == "geldstapel" else Vector3(0.12, 0.02, 0.085)
			var bm := StandardMaterial3D.new()
			bm.albedo_color = Color(0.36, 0.52, 0.34) if kind == "geldstapel" else Color(0.32, 0.2, 0.12)
			return ItemView.create(kind, box, bm)
	match kind:
		"pistole":
			return WeaponModels.build("pistol")
		"messer":
			return WeaponModels.build("knife")
		"flasche":
			return load("res://scripts/items/bottle_view.gd").create(0)
	var h := Hands.new()
	root.add_child(h)
	var src: Node3D = {"handy": h.prop_phone, "geldhand": h.prop_cash, "joint": h.prop_joint, "huelse": h.get_node_or_null("Shell0")}.get(kind, h.prop_goods)
	if h.has_method("set_goods"):
		h.call("set_goods", {"tuete_harz": "Platanenharz", "tuete_mische": "Veedelsmische"}.get(kind, ""))
	var out := src.duplicate() as Node3D
	out.visible = true
	out.transform = Transform3D.IDENTITY
	h.queue_free()
	var root_node := Node3D.new()
	root_node.add_child(out)
	return root_node


func _pose(hands: Hands, kind: String) -> void:
	hands.stop_carry()
	hands.stop_phone()
	hands.prop_goods.visible = false
	hands.handover_left = 0.0
	hands._remove_weapon()
	hands._set_fist("")
	hands.gun_drawn = false
	hands.set_aim(0.0)
	hands.mode = Hands.Mode.REST
	if WEAPON_OF.has(kind):
		hands.set_weapon(WEAPON_OF[kind])
		hands.set_aim(1.0 if kind == "mpziel" else 0.0)
	match kind:
		"geld":
			hands.start_handover(9999.0, false)
		"joint":
			hands.start_joint(9999.0)
		"dose", "stein", "ziegel":
			var k := String({"dose": "can", "stein": "stone"}.get(kind, "brick"))
			var n := Node3D.new()
			n.add_child(load("res://scripts/actions/throwable.gd").view_of(k))
			hands.update_motion(0.016, 0.0, 0.0, false)
			hands.start_carry(k, n, CarryBalance.raw_shapes(CarryBalance.SHAPES[k]), {"r": CarryBalance.GRIPS[k]}, CarryBalance.HELD[k])
			hands.carry_grab = 1.0
		"pistole":
			hands.set_weapon("pistol")
		"zielen":
			hands.set_weapon("pistol")
			hands.set_aim(1.0)
		"messer":
			hands.set_weapon("knife")
		"handy":
			hands.start_phone()
		"tuete":
			hands.start_handover(9999.0, true)
		"flasche":
			var node := Node3D.new()
			node.add_child(load("res://scripts/actions/throwable.gd").view_of("bottle"))
			hands.update_motion(0.016, 0.0, 0.0, false)
			hands.start_carry("bottle", node, CarryBalance.raw_shapes(CarryBalance.SHAPES["bottle"]), {"r": CarryBalance.GRIPS["bottle"]}, CarryBalance.HELD["bottle"])
			hands.carry_grab = 1.0
	for i in 90:
		if kind == "schlagring":
			hands.guard_time = 1.0           # Deckung, sonst ist die Faust nicht im Bild
		hands.update_motion(0.016, 0.0, 0.0, false)


## Alles auf einer Platte vor der Kamera, wie es am Boden oder auf einem Tisch liegt: „boden“ die ersten fünf, „boden2“ Waffen, „boden3“ der Rest.
func _ground(holder: Node3D, cam: Camera3D, id := "boden") -> void:
	cam.fov = 45.0
	cam.look_at_from_position(SPOT[0], SPOT[0] + Vector3(0, -0.75, -1.0))
	holder.top_level = true
	holder.global_transform = Transform3D(Basis.IDENTITY, SPOT[0] + Vector3(0, -0.62, -0.7))
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.1, 0.03, 0.62)
	plate.mesh = box
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.32, 0.27, 0.22)
	pm.roughness = 0.6
	plate.material_override = pm
	plate.position.y = -0.015
	holder.add_child(plate)
	var where := {"pistole": [Vector3(-0.36, 0.018, 0.02), Vector3(0, 60, 90)], "messer": [Vector3(-0.08, 0.012, 0.2), Vector3(90, 0, 70)], "flasche": [Vector3(0.0, 0, -0.1), Vector3(0, 10, 0)],
			"handy": [Vector3(0.2, 0.006, 0.06), Vector3(-90, 0, -14)], "tuete": [Vector3(0.36, 0.012, 0.08), Vector3(-90, 0, 12)]}
	if id == "boden2":
		cam.fov = 54.0
		where = {"flinte": [Vector3(0.14, 0.02, -0.24), Vector3(0, 94, 90)], "schlaeger": [Vector3(-0.38, 0.036, -0.12), Vector3(0, 3, -90)], "latte": [Vector3(-0.42, 0.038, 0.24), Vector3(0, -2, -90)],
				"brechstange": [Vector3(-0.36, 0.014, 0.02), Vector3(90, 90, 0)], "mp": [Vector3(0.34, 0.02, 0.07), Vector3(0, 78, 90)], "revolver": [Vector3(-0.02, 0.022, 0.1), Vector3(0, 70, 90)],
				"scherbe": [Vector3(0.38, 0.036, -0.08), Vector3(0, 25, -90)], "schlagring": [Vector3(-0.36, 0.006, 0.12), Vector3(-90, 0, 12)]}
	elif id == "boden3":
		where = {"tasche": [Vector3(-0.24, 0, -0.1), Vector3(0, 16, 0)], "kasten": [Vector3(0.28, 0, -0.12), Vector3(0, -18, 0)], "geldstapel": [Vector3(0.1, 0.03, 0.17), Vector3(0, 6, 0)],
				"dose": [Vector3(-0.38, 0, 0.19), Vector3(0, 10, 0)], "stein": [Vector3(-0.26, 0, 0.21), Vector3(0, 10, 0)], "ziegel": [Vector3(0.42, 0, 0.18), Vector3(0, -14, 0)],
				"boerse": [Vector3(-0.12, 0.01, 0.2), Vector3(0, 14, 0)]}
	for k: String in where:
		var it := _item(k)
		it.position = where[k][0]
		it.rotation_degrees = where[k][1]
		holder.add_child(it)


# --- gestellter Hintergrund ---

func _stage() -> Node:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = _env
	root.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-48, 35, 0)
	root.add_child(_sun)
	return null


func _stage_time(t: String) -> void:
	var night := t.begins_with("nacht")
	var rain := t.ends_with("regen")
	_env.background_color = Color(0.05, 0.055, 0.08) if night else (Color(0.42, 0.45, 0.48) if rain else Color(0.55, 0.62, 0.7))
	_env.ambient_light_color = Color(0.4, 0.45, 0.62) if night else Color(0.75, 0.8, 0.9)
	_env.ambient_light_energy = 0.25 if night else 0.9
	_sun.light_color = Color(1.0, 0.78, 0.5) if night else Color(1.0, 0.96, 0.9)
	_sun.light_energy = 0.35 if night else (0.25 if rain else 1.2)
	RenderingServer.global_shader_parameter_set("probe_nacht", 1.0 if night else 0.0)
	RenderingServer.global_shader_parameter_set("probe_zenit", Color(0.02, 0.025, 0.05) if night else Color(0.25, 0.42, 0.75))
	RenderingServer.global_shader_parameter_set("probe_horizont", Color(0.05, 0.05, 0.07) if night else Color(0.75, 0.8, 0.85))
	RenderingServer.global_shader_parameter_set("probe_guete", 0 if String(_opts.get("stufe", "")) == "niedrig" else 2)
	ItemLook.level_changed(0 if String(_opts.get("stufe", "")) == "niedrig" else 2)
	ItemLook.set_wet(1.0 if rain else 0.0)


# --- in der Stadt ---

func _load_world() -> Node:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_items.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_viewport().disable_3d = true            # beim Laden nichts zeichnen
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "0", "menu": "0", "nocustomers": "1", "nopatrol": "1", "systems": "life,shops,finds", "grafik": String(_opts.get("stufe", "hoch")),
			"gegenstaende": "0" if _opts.has("alt") else "1"}
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	main.day_night.running = false
	gs.tips_enabled = false
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	return main


func _world_time(main: Node, t: String) -> void:
	root.get_viewport().disable_3d = true
	main.player.global_position = SPOT[0] - Vector3(0.0, 1.6, 0.0)
	var life: Node = main.systems.get("life")
	if life != null:
		life.set_weather("shower" if t.ends_with("regen") else "clear", true)
		if not t.ends_with("regen"):
			life.model.wet = 0.0
			life.model.puddle = 0.0
	main.day_night.hour = float(TIMES[t])
	main.day_night.target_hour = main.day_night.hour
	main.day_night.apply()
	root.get_node("GameState").hour = main.day_night.hour
	for i in 240:
		await process_frame
	root.get_viewport().disable_3d = false
