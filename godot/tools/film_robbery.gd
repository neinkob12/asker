extends SceneTree
## Film eines Überfalls ohne Stadt (docs/ueberfaelle.md): der Verkäufer leert die Kasse, oder jemand gibt auf der Straße die Geldbörse her.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --fixed-fps 60 --resolution 960x600 --script tools/film_robbery.gd -- --out=<ordner> --laden=<kennung oder art> [--blick=kunde]
## --szene=laden|strasse  --blick=kunde|seite|hinten|oben|nah  --sek=9 --dichte=4 (jedes vierte Bild) --charakter=timid|calm|stubborn|alarm
## --person=<samen>  --buendel=4  --weg=<x:z> (Verkäufer steht anfangs dort)

var _cam: Camera3D


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.58)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	_cam = Camera3D.new()
	_cam.near = 0.03
	root.add_child(_cam)
	_cam.make_current()
	if _opt("szene", "laden") == "strasse":
		await _street()
	elif _opt("szene", "") == "angst":
		await _fear()
	else:
		await _shop()
	quit()


## Alle aufgenommenen Arten von Angst nebeneinander, wie sie jeder Bedrohte zeigt. --art=up|duck  --blick=vorn|seite
func _fear() -> void:
	var mode := _opt("art", "up")
	var all: Array = (load("res://scripts/crime/panic_pose.gd") as GDScript).clips(mode)
	var people: Array = []
	var stage: GDScript = load("res://tools/robbery_stage.gd")
	var side := _opt("blick", "vorn") == "seite"
	for i in all.size():
		var st: RefCounted = stage.street(self, [11, 3, 12, 21, 14, 27, 5][i])
		if i > 0:
			st.room.get_child(1).free()                       # ein Licht reicht
		st.clerk.global_position = Vector3(0.0, 0.02, -i * 1.05) if side else Vector3((i - (all.size() - 1) * 0.5) * 1.05, 0.02, 0)
		people.append(st.clerk)
	_cam.fov = 19.0
	_cam.position = Vector3(8.0, 1.3, -(all.size() - 1) * 0.525) if side else Vector3(0, 1.4, 8.0)
	_cam.look_at(Vector3(0, 0.95, -(all.size() - 1) * 0.525) if side else Vector3(0, 0.95, 0))
	for i in 30:
		await process_frame
	for i in all.size():
		var p: Node3D = people[i]
		p.threaten(p.global_position + Vector3(0, 0, 4))
		p.threat_mode = mode
		await physics_frame
		await process_frame
		p.hands_layer.panic._clip = all[i]
		p.hands_layer.panic._mirror = false
	print(all.map(func(c: Dictionary) -> String: return c["name"]))
	await _film(_opt("name", "angst_" + mode), func() -> void: pass)


func _film(name_of: String, aim: Callable) -> void:
	var dir := _opt("out", "/tmp").path_join(name_of)
	DirAccess.make_dir_recursive_absolute(dir)
	var every := int(_opt("dichte", "4"))
	RenderingServer.render_loop_enabled = false
	for k in int(float(_opt("vor", "0")) * 60.0):          # --vor: so viele Sekunden überspringen
		await process_frame
	RenderingServer.render_loop_enabled = true
	for f in int(float(_opt("sek", "9")) * 60.0 / every):
		aim.call()
		RenderingServer.render_loop_enabled = false            # dazwischen läuft nur das Spiel, gezeichnet wird, was gespeichert wird
		for k in every - 1:
			await process_frame
		RenderingServer.render_loop_enabled = true
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%04d.png" % [dir, f])
	print("Bilder in ", dir)


func _shop() -> void:
	var want := _opt("laden", "kiosk")
	var shop := {}
	for s: Dictionary in ShopKinds.shops():
		if String(s["id"]) == want or (shop.is_empty() and bool(s.get("enterable", false)) and ShopKinds.interior(s, ShopKinds.def_of(s)) == want):
			shop = s
	RoomKit.light_factor = ShopBalance.LIGHT_DAY
	RoomKit.daylight = 1.0
	var st: RefCounted = (load("res://tools/robbery_stage.gd") as GDScript).make(self, shop, int(_opt("person", "-1")))
	print("Laden ", shop["id"], " ", st.interior)
	if _opt("weg", "") != "":
		var p := _opt("weg", "").split(":")
		st.clerk.global_position = Vector3(float(p[0]), 0.02, float(p[1]))
	var t: Dictionary = st.info["till"]
	var till: Vector3 = t["at"]
	var pad: Vector3 = (t["pads"][0] as Array)[0]
	var side := signf(pad.x - till.x)
	var view := _opt("blick", "kunde")
	var aim := func() -> void:
		var c: Vector3 = st.clerk.global_position
		match view:
			"kunde":
				_cam.fov = 58.0
				_cam.position = st.customer() + Vector3(side * 0.1, 1.62, 0.35)
				_cam.look_at(Vector3(lerpf(c.x, till.x, 0.4), 1.18, c.z))
			"seite":
				_cam.fov = 55.0
				_cam.position = Vector3(till.x + side * 1.9, 1.75, till.z - 0.1)
				_cam.look_at(Vector3(till.x, 1.1, till.z - 0.45))
			"hinten":
				_cam.fov = 70.0
				_cam.position = Vector3(till.x + side * 0.95, 1.9, till.z - 0.85)
				_cam.look_at(Vector3(till.x, 1.0, till.z - 0.15))
			"nah":
				_cam.fov = 40.0
				_cam.position = Vector3(pad.x + side * 0.55, 1.62, pad.z + 0.55)
				_cam.look_at(Vector3(lerpf(pad.x, till.x, 0.5), 1.03, pad.z - 0.2))
			"oben":
				_cam.fov = 50.0
				_cam.position = Vector3(till.x + side * 0.15, 2.35, till.z - 0.25)
				_cam.look_at(Vector3(till.x + side * 0.15, 1.0, till.z - 0.24), Vector3(0, 0, -1))
	aim.call()
	RenderingServer.render_loop_enabled = false
	for i in 40:
		await process_frame
	RenderingServer.render_loop_enabled = true
	var act: Node = st.rob(st.customer(), _opt("charakter", ""), int(_opt("buendel", "4")))
	var t0 := [0]
	act.finished.connect(func() -> void: print("fertig nach %.2f s, Weg %.2f s, gesetzt %s, Griffe (mm) %s" % [t0[0] / 60.0, act.walked, act.jumped,
			act.grabs.map(func(g: float) -> int: return int(g * 1000.0))]))
	process_frame.connect(func() -> void: t0[0] += 1)
	if _opt("hand", "") != "":
		var pl := await _player(st.customer(), Vector3(lerpf(pad.x, till.x, 0.5), 1.2, till.z - 0.4), _opt("hand", ""))
		aim = func() -> void: pass
		act.finished.connect(func() -> void: create_timer(0.7).timeout.connect(func() -> void: pl.hands.take_thing(act.pile)))
	await _film(_opt("name", "laden_" + st.interior), aim)


## --blick=du (Augen des Spielers)|seite|nah  --person=<samen>  --art=notes|whole|throw|fight  --ort=hose|jacke
## Mit echtem Spieler (`--hand=pistol`): seine Augen und seine Hände.
func _player(at: Vector3, look: Vector3, weapon: String) -> Node3D:
	var pl: Node3D = (load("res://scripts/player.gd") as GDScript).new()
	pl.position = at + Vector3(0, 0.05, 0)
	root.add_child(pl)
	await process_frame
	var d := look - (at + Vector3(0, 1.62, 0))
	pl.rotation.y = atan2(-d.x, -d.z)
	pl.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	pl.camera.make_current()
	pl.hands.variation = false
	pl.hands.set_weapon(weapon)
	return pl


func _street() -> void:
	var st: RefCounted = (load("res://tools/robbery_stage.gd") as GDScript).street(self, int(_opt("person", "11")))
	var ped: Node3D = st.clerk
	var eye := Vector3(0, 1.62, 1.9)
	var view := _opt("blick", "du")
	var aim := func() -> void:
		match view:
			"du":
				_cam.fov = 34.0
				_cam.position = eye
				_cam.look_at(ped.global_position + Vector3(0, 1.22, 0))
			"seite":
				_cam.fov = 48.0
				_cam.position = Vector3(1.9, 1.5, 0.9)
				_cam.look_at(Vector3(0, 1.05, 0.2))
			"nah":
				_cam.fov = 34.0
				_cam.position = Vector3(0.35, 1.6, 1.3)
				_cam.look_at(Vector3(0, 1.13, 0.2))
	aim.call()
	for i in 30:
		await process_frame
	var pl: Node3D = null
	if _opt("hand", "") != "":
		pl = await _player(Vector3(0, 0, 1.75), Vector3(0, 1.25, 0), _opt("hand", ""))
		aim = func() -> void: pass
		RenderingServer.render_loop_enabled = false
		for i in 60:
			await process_frame
		RenderingServer.render_loop_enabled = true
	var act: Node = st.hold_up(Vector3(0, 0, 1.9), _opt("art", ""), _opt("ort", ""))
	print("Person ", _opt("person", "11"), " ", act.plan, " ", act.from, " Hand ", act._t_hand)
	act.offered.connect(func() -> void:
		print("fertig, hält hin bei ", act.tips_world(act._o_hand))
		var v: Node3D = act.hand_over()
		if pl != null and v != null and not v is RigidBody3D:
			pl.hands.take_thing(v)
		elif v != null and not v is RigidBody3D:
			v.queue_free()
		act.ped._begin_flee())
	await _film(_opt("name", "strasse"), aim)
