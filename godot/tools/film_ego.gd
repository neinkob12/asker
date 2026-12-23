extends SceneTree
## Film aus den Augen des Spielers (Auftrag 59, Session „Ego“): dieselbe Szene einmal mit den alten, einmal mit den neuen Bewegungen,
## danach nebeneinander. Der echte Spieler (`player.gd`) läuft in einem Prüfraum mit Kacheln, Kisten, Wand und einem Sandsack;
## die Tasten drückt das Skript. Beschreibung: docs/haende.md, „Neue Bewegung“.
##
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --fixed-fps 60 --resolution 640x480 \
##     --script tools/film_ego.gd -- --nur=pistole --out=/ordner [--stil=alt|neu] [--licht=tag|nacht] [--fov=78] [--zeitlupe=2]
##
## `--stil`: nur eine Seite (schneller). `--zeitlupe=2`: halbes Tempo im Film. `--bogen=von,bis,schritt`: statt des Films ein Bogen aus Einzelbildern
## (Sekunden), gut zum Prüfen von Zeiten. `--groesse=640x480`. Szenen stehen in `SCENES`: [Sekunde, Befehl, Wert …].

const SCENES := {
	"pistole": {"titel": "Pistole", "sek": 17.5, "do": [
		[0.6, "waffe", "pistol"], [1.6, "blick", 70.0, 0.0, 0.35], [2.1, "blick", -80.0, 6.0, 0.4],
		[2.9, "taste", "move_forward"], [4.7, "taste", "sprint"], [6.5, "los", "sprint"], [6.8, "los", "move_forward"],
		[7.3, "schuss"], [7.75, "schuss"], [8.05, "schuss"], [8.8, "ziel", 1.0], [9.5, "schuss"], [9.95, "schuss"], [10.25, "schuss"], [10.9, "ziel", 0.0],
		[11.5, "nachladen", 1.6], [14.0, "taste", "jump"], [14.1, "los", "jump"], [15.6, "waffe", ""]]},
	"ziehen": {"titel": "Ziehen", "sek": 2.0, "do": [[0.3, "waffe", "pistol"], [1.2, "waffe", ""]]},
	"laufen": {"titel": "Laufen", "sek": 5.0, "do": [[0.0, "waffe", "pistol"], [0.6, "taste", "move_forward"], [2.2, "taste", "sprint"], [3.8, "schuss"], [4.4, "los", "sprint"], [4.4, "los", "move_forward"]]},
	"schiessen": {"titel": "Schießen", "sek": 4.0, "do": [[0.0, "waffe", "pistol"], [0.8, "schuss"], [1.2, "schuss"], [1.48, "schuss"], [2.0, "ziel", 1.0], [2.6, "schuss"], [3.0, "schuss"], [3.4, "ziel", 0.0]]},
	"laden": {"titel": "Nachladen", "sek": 3.0, "do": [[0.0, "waffe", "pistol"], [0.8, "nachladen", 1.6]]},
	"revolver": {"titel": "Revolver", "sek": 10.6, "do": [[0.2, "waffe", "revolver"], [1.2, "schuss"], [2.0, "schuss"], [2.8, "nachladen", 3.1], [6.2, "taste", "move_forward"], [6.2, "taste", "sprint"], [8.0, "los", "sprint"], [8.0, "los", "move_forward"], [8.4, "ziel", 1.0], [9.0, "schuss"], [9.8, "ziel", 0.0]]},
	"mp": {"titel": "Maschinenpistole", "sek": 10.0, "do": [[0.2, "waffe", "smg"], [1.0, "salve", 12], [2.4, "nachladen", 2.1], [4.9, "taste", "move_forward"], [4.9, "taste", "sprint"], [6.8, "los", "sprint"], [6.8, "los", "move_forward"], [7.2, "ziel", 1.0], [7.8, "salve", 8], [8.8, "ziel", 0.0]]},
	"schrot": {"titel": "Schrotflinte", "sek": 11.0, "do": [[0.2, "waffe", "shotgun"], [1.0, "schuss"], [2.0, "schuss"], [3.2, "patronen", 3], [5.5, "taste", "move_forward"], [5.5, "taste", "sprint"], [7.4, "los", "sprint"], [7.4, "los", "move_forward"], [8.0, "ziel", 1.0], [8.6, "schuss"], [10.0, "ziel", 0.0]]},
	"wand": {"titel": "Einschläge", "sek": 2.2, "do": [[0.0, "waffe", "smg"], [0.3, "blick", 72.0, 0.0, 0.5], [1.0, "salve", 8]]},
	"schlaeger": {"titel": "Schläger", "sek": 8.0, "do": [[0.2, "waffe", "bat"], [1.00, "hieb"], [1.72, "hieb"], [2.44, "hieb"], [3.76, "sack", 1.15], [3.86, "hieb"], [4.58, "hieb"], [5.56, "sack", 0.0], [5.66, "taste", "move_forward"], [5.66, "taste", "sprint"], [7.36, "los", "sprint"], [7.36, "los", "move_forward"]]},
	"messer": {"titel": "Messer", "sek": 7.0, "do": [[0.2, "waffe", "knife"], [1.00, "hieb"], [1.40, "hieb"], [1.80, "hieb"], [2.80, "sack", 1.15], [2.90, "hieb"], [3.30, "hieb"], [4.60, "sack", 0.0], [4.70, "taste", "move_forward"], [4.70, "taste", "sprint"], [6.40, "los", "sprint"], [6.40, "los", "move_forward"]]},
	"eisen": {"titel": "Brechstange", "sek": 7.0, "do": [[0.2, "waffe", "crowbar"], [1.00, "hieb"], [1.58, "hieb"], [2.76, "sack", 1.15], [2.86, "hieb"], [3.44, "hieb"], [4.56, "sack", 0.0], [4.66, "taste", "move_forward"], [4.66, "taste", "sprint"], [6.36, "los", "sprint"], [6.36, "los", "move_forward"]]},
	"latte": {"titel": "Holzlatte", "sek": 7.5, "do": [[0.2, "waffe", "plank"], [1.00, "hieb"], [1.86, "hieb"], [3.32, "sack", 1.15], [3.42, "hieb"], [4.28, "hieb"], [5.12, "sack", 0.0], [5.22, "taste", "move_forward"], [5.22, "taste", "sprint"], [6.92, "los", "sprint"], [6.92, "los", "move_forward"]]},
	"scherbe": {"titel": "Abgebrochene Flasche", "sek": 6.8, "do": [[0.2, "waffe", "broken_bottle"], [1.00, "hieb"], [1.48, "hieb"], [2.56, "sack", 1.15], [2.66, "hieb"], [3.14, "hieb"], [4.36, "sack", 0.0], [4.46, "taste", "move_forward"], [4.46, "taste", "sprint"], [6.16, "los", "sprint"], [6.16, "los", "move_forward"]]},
	"alltag": {"titel": "Handy, Übergabe, Geld, Joint, Zugreifen", "sek": 12.6, "do": [
		[0.4, "handy", true], [2.0, "handy", false], [2.8, "geben", 1.5, true], [5.0, "geben", 0.5, false], [6.2, "joint", 3.2],
		[10.2, "greifen"], [11.0, "waffe", "pistol"], [11.8, "greifen"]]},
	"rauchen": {"titel": "Joint rauchen", "sek": 7.8, "do": [[0.2, "rauchen", "stand"]]},
	"rauchen_boden": {"titel": "Joint am Boden", "sek": 3.9, "do": [[0.2, "rauchen", "down"]]},
	"wurf": {"titel": "Flasche werfen", "sek": 8.6, "do": [
		[0.0, "flasche", 3], [1.0, "halten"], [1.85, "lassen"], [3.4, "halten"], [3.5, "lassen"], [5.0, "halten"], [5.6, "ablegen"], [6.2, "flasche", 1], [6.8, "halten"], [7.5, "lassen"]]},
	"ziegel": {"titel": "Ziegel werfen, mit Waffe greifen", "sek": 6.6, "do": [
		[0.0, "flasche", 1, "brick"], [0.8, "halten"], [1.6, "lassen"], [3.0, "waffe", "pistol"], [4.2, "greifen"], [5.2, "waffe", "knife"], [6.0, "greifen"]]},
	"faust": {"titel": "Faustschläge", "sek": 6.4, "do": [
		[0.0, "sack", 1.15], [0.8, "schlag", "jab", 0], [1.22, "schlag", "over", 1], [1.68, "schlag", "hook", 0], [2.14, "schlag", "upper", 1],
		[3.2, "sack", 0.0], [3.5, "schlag", "hook", 0], [4.0, "schlag", "body", 0], [4.5, "sack", 1.15], [4.6, "laden", 0.45], [5.1, "schlag", "heavy", 1, 1.0]]},
}


## Stellvertreter für `main.gd`: gerade so viel, dass das System „Aktionen“ läuft
class Stage:
	extends Node3D
	var args := {}
	var player: Node
	var hud: Node = null
	var menus: Node = null
	var systems := {}
	var current_vehicle: Node = null
	var physprops: Node = null
	var busy_scene := false
	var game_ready := true

	func player_mode() -> String:
		return ""


var stage: Stage
var pl                                  # Player (erst zur Laufzeit geladen: braucht Autoloads)
var act
var fx                                  # `GunFx`: Rauch, Staub, Hülsen
var bag: Node3D
var bag_v := 0.0
var bag_a := 0.0
var bag_dir := Vector3.FORWARD
var turn := Vector2.ZERO
var turn_left := 0.0
var reload_t := -1.0
var reload_len := 1.6
var charge_left := 0.0
var burst := 0
var burst_t := 0.0
var rounds := 0


func _opt(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + k + "="):
			return String(a).substr(k.length() + 3)
	return d


func _initialize() -> void:
	await process_frame
	var out := _opt("out", "/tmp")
	var dims := _opt("groesse", "640x480").split("x")
	root.size = Vector2i(int(dims[0]), int(dims[1]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(out)
	for name in _opt("nur", "pistole").split(","):
		var styles := ["alt", "neu"] if _opt("stil", "") == "" else [_opt("stil", "")]
		var dirs := []
		for s in styles:
			dirs.append(await _record(name, s, out))
		if _opt("bogen", "") == "":
			_encode(name, styles, dirs, out)
	quit()


func _room(night: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.07) if night else Color(0.60, 0.67, 0.75)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.38, 0.6) if night else Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.28 if night else 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	if night:
		for z in [-4.0, -14.0, -26.0]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(3.5, 4.5, z)
			lamp.light_color = Color(1.0, 0.8, 0.5)
			lamp.light_energy = 3.0
			lamp.omni_range = 12.0
			stage.add_child(lamp)
	else:
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(35), 0)
		sun.light_energy = 1.1
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 30.0
		stage.add_child(sun)
	_block(Vector3(80, 1, 120), Vector3(0, -0.5, -40), Color(0.44, 0.44, 0.43), 160.0)
	_block(Vector3(1, 6, 110), Vector3(-7, 3, -40), Color(0.62, 0.5, 0.4), 40.0)
	_block(Vector3(1, 6, 110), Vector3(9, 3, -40), Color(0.5, 0.52, 0.55), 40.0)
	_block(Vector3(20, 6, 1), Vector3(0, 3, -60), Color(0.6, 0.58, 0.5), 20.0)
	for i in 12:
		_block(Vector3(0.7, 0.7 + (i % 3) * 0.4, 0.7), Vector3(-4.5 if i % 2 == 0 else 5.0, 0.5, -4.0 - i * 4.0), Color.from_hsv(0.08 * i, 0.45, 0.55), 1.0)


func _block(size: Vector3, pos: Vector3, col: Color, tiles: float) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = pos
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var img := Image.create(32, 32, true, Image.FORMAT_RGB8)
	for y in 32:
		for x in 32:
			img.set_pixel(x, y, col if (x / 16 + y / 16) % 2 == 0 else col.darkened(0.16))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.5
	mi.material_override = m
	body.add_child(mi)
	stage.add_child(body)


## Sandsack: hängt an einer Kette und schwingt weg, wenn er getroffen wird (nur Bild)
func _build_bag() -> void:
	bag = Node3D.new()
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.19
	cm.bottom_radius = 0.2
	cm.height = 1.15
	mi.mesh = cm
	mi.position.y = -1.75
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.12, 0.1)
	m.roughness = 0.6
	mi.material_override = m
	bag.add_child(mi)
	var ch := MeshInstance3D.new()
	var c2 := CylinderMesh.new()
	c2.top_radius = 0.015
	c2.bottom_radius = 0.015
	c2.height = 1.2
	ch.mesh = c2
	ch.position.y = -0.6
	bag.add_child(ch)
	bag.position = Vector3(0, -50, 0)
	stage.add_child(bag)


func _setup(style: String) -> void:
	(load("res://scripts/figures/mocap_style.gd") as GDScript).call("force", style == "neu")
	(load("res://scripts/hand_motion.gd") as GDScript).call("force", style == "neu")
	stage = Stage.new()
	root.add_child(stage)
	_room(_opt("licht", "tag") == "nacht")
	_build_bag()
	fx = (load("res://scripts/weapons/gun_fx.gd") as GDScript).new()
	stage.add_child(fx)
	pl = (load("res://scripts/player.gd") as GDScript).new()
	stage.player = pl
	pl.position = Vector3(0, 0.05, 0)
	stage.add_child(pl)
	pl.hands.variation = false
	act = (load("res://scripts/actions/actions_system.gd") as GDScript).new()
	stage.add_child(act)
	act.setup(stage)
	act.hud_ui.layer = -100
	act.hud_ui.offset = Vector2(0, 5000)        # aus dem Bild (`visible` setzt die Anzeige je Bild selbst)
	pl.hands.strike_contact.connect(func(kind: String, side: int, power: float) -> void:
		if kind != "throw" and kind != "shove" and bag.position.y > 0.0:
			pl.hands.strike_landed(1.0 + 0.5 * power)
			var d: Vector3 = (load("res://scripts/hand_fight.gd") as GDScript).call("data", kind)["dir"]
			bag_dir = Vector3(d.x * (1.0 if side == 1 else -1.0), 0, -d.z).normalized()
			bag_v += 1.9 + power * 1.6)
	pl.hands.swing_hit.connect(func(kind: String) -> void:
		if bag.position.y > 0.0:
			pl.hands.swing_landed(1.0)
			bag_dir = Vector3(-0.7, 0, -0.7).normalized()
			bag_v += 0.8 if kind in ["knife", "broken_bottle"] else 2.6)
	turn_left = 0.0
	reload_t = -1.0
	charge_left = 0.0
	bag_a = 0.0
	bag_v = 0.0


func _fire() -> void:
	var d: Dictionary = (load("res://scripts/weapons/weapon_defs.gd") as GDScript).call("get_def", pl.hands.weapon_id)
	pl.hands.fire_kick(float(d.get("recoil_kick", 0.055)))
	# Einschlag wie im Spiel; `--material=metal` zeigt ein anderes Material als Putz
	var cam: Camera3D = pl.camera
	var dir := -cam.global_basis.z
	var kind := _opt("material", "stone")
	for i in int(d.get("pellets", 1)):
		var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * tan(deg_to_rad(float(d.get("pellet_spread_deg", 1.0))))
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + (dir + off * 0.6) * 70.0, 1))
		if not hit.is_empty() and i % 3 == 0:
			fx.call("impact", kind, hit["position"], hit["normal"], dir)
	pl.gun_recoil.fire(pl.hands.weapon_id, pl.aiming)


func _do(e: Array) -> void:
	var h = pl.hands
	match String(e[1]):
		"waffe":
			h.set_weapon(e[2])
			pl.weapon_drawn = e[2] != ""
		"taste":
			Input.action_press(e[2])
		"los":
			Input.action_release(e[2])
		"blick":
			turn = Vector2(e[2], e[3]) / float(e[4])
			turn_left = e[4]
		"schuss":
			_fire()
		"handy":
			if e[2]:
				h.start_phone()
			else:
				h.stop_phone()
		"geben":
			h.start_handover(e[2], e[3])
		"joint":
			h.start_joint(e[2])
		"rauchen":
			h.start_smoke(e[2])
		"greifen":
			h.motion.daily.reach() if h.motion != null else null
		"hieb":
			h.swing("")
		"salve":
			burst = int(e[2])
			burst_t = 0.0
		"patronen":
			rounds = int(e[2]) - 1
			reload_t = 0.0
			reload_len = 0.55
		"ziel":
			if e[2] > 0.5:
				Input.action_press("block")
			else:
				Input.action_release("block")
		"nachladen":
			reload_t = 0.0
			reload_len = e[2]
		"flasche":
			for i in int(e[2]):
				act.throwing.carried.append(String(e[3]) if e.size() > 3 else "bottle")
		"halten":
			act.test_captured = true          # das System hält die Taste selbst: Prüfhaken statt Maus
			act.test_attack = true
			act.throwing.begin_charge()
		"lassen":
			act.test_attack = false
		"ablegen":
			act.throwing.drop_held()
			act.test_attack = false
		"sack":
			bag.position = pl.global_position + Vector3(0, 3.1, -float(e[2])) if e[2] > 0.0 else Vector3(0, -50, 0)
		"laden":
			charge_left = e[2]
		"schlag":
			h.set_charge(0.0)
			h.punch(int(e[3]), e[2], float(e[4]) if e.size() > 4 else 0.0, 0.0)


func _record(name: String, style: String, out: String) -> String:
	_setup(style)
	var sc: Dictionary = SCENES[name]
	var dir := out.path_join("%s_%s_bilder" % [name, style])
	DirAccess.make_dir_recursive_absolute(dir)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 30:
		await process_frame
	var todo: Array = (sc["do"] as Array).duplicate()
	var sheet := _opt("bogen", "")
	var span := PackedFloat32Array([0.0, float(_opt("sek", str(sc["sek"]))), 1.0 / 60.0])   # `--sek=2.6` kürzt den Film
	if sheet != "":
		var p := sheet.split(",")
		span = PackedFloat32Array([float(p[0]), float(p[1]), float(p[2])])
	var shots: Array[Image] = []
	var next := span[0]
	var n := 0
	var dt := 1.0 / 60.0
	for f in int(minf(float(sc["sek"]), span[1] + 0.001) * 60.0) + 1:
		var t := f * dt
		while not todo.is_empty() and float(todo[0][0]) <= t + 0.0001:
			_do(todo.pop_front())
		if turn_left > 0.0:
			turn_left -= dt
			pl.rotate_y(deg_to_rad(-turn.x * dt))
			pl.pitch += deg_to_rad(turn.y * dt)
		if reload_t >= 0.0:
			reload_t += dt
			pl.hands.set_reload(reload_t / reload_len if reload_t < reload_len else -1.0)
			if reload_t >= reload_len:
				reload_t = -1.0
				if rounds > 0:
					rounds -= 1
					reload_t = 0.0
					pl.hands.set_reload(0.0)
		if burst > 0:
			burst_t -= dt
			if burst_t <= 0.0:
				burst_t += 0.075
				burst -= 1
				_fire()
		if charge_left > 0.0:
			charge_left -= dt
			pl.hands.set_charge(1.0 - charge_left / 0.45)
		bag_v += (-38.0 * bag_a - 2.4 * bag_v) * dt
		bag_a += bag_v * dt
		var ax := Vector3.UP.cross(bag_dir).normalized()
		bag.basis = Basis(-ax, bag_a * 0.45)
		if _opt("fov", "") != "":
			pl.camera.fov = float(_opt("fov", ""))
		var wanted := t + 0.0001 >= next
		RenderingServer.render_loop_enabled = wanted      # Bilder, die niemand sieht, werden nicht gerechnet
		await process_frame
		if wanted and (sheet != "" or f % int(_opt("dichte", "1")) == 0):
			next += span[2]
			var img := root.get_texture().get_image()
			if sheet != "":
				shots.append(img)
			else:
				img.save_jpg(dir.path_join("%05d.jpg" % n), 0.93)
				n += 1
	RenderingServer.render_loop_enabled = true
	for a in ["move_forward", "sprint", "block", "jump"]:
		Input.action_release(a)
	stage.queue_free()
	await process_frame
	await process_frame
	if sheet != "":
		_contact(shots, span, out.path_join("%s_%s.jpg" % [name, style]))
	return dir


## Bogen aus Einzelbildern, sechs je Reihe
func _contact(shots: Array[Image], span: PackedFloat32Array, path: String) -> void:
	var w := 420
	var h := int(w * float(root.size.y) / root.size.x)
	var cols := 5
	var big := Image.create(w * cols, h * ceili(shots.size() / float(cols)), false, Image.FORMAT_RGB8)
	for i in shots.size():
		var im := shots[i]
		im.convert(Image.FORMAT_RGB8)
		im.resize(w, h, Image.INTERPOLATE_BILINEAR)
		big.blit_rect(im, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	big.save_jpg(path, 0.9)
	print("Bogen: ", path, " ab ", span[0], " je ", span[2], " s")


func _encode(name: String, styles: Array, dirs: Array, out: String) -> void:
	var slow := float(_opt("zeitlupe", "1"))
	var rate := str(60.0 / float(_opt("dichte", "1")) / slow)
	var args := ["-y", "-loglevel", "error"]
	for d in dirs:
		args.append_array(["-framerate", rate, "-i", String(d).path_join("%05d.jpg")])
	var draw := "drawtext=text='%s':x=14:y=12:fontsize=26:fontcolor=white:borderw=3:bordercolor=black@0.7"
	var filter := ""
	for i in dirs.size():
		filter += ("[%d:v]" + draw + "[v%d];") % [i, String(styles[i]).to_upper(), i]
	filter += "[v0][v1]hstack[o]" if dirs.size() == 2 else "[v0]null[o]"
	var mp4 := out.path_join("%s%s.mp4" % [name, "" if dirs.size() == 2 else "_" + String(styles[0])])
	args.append_array(["-filter_complex", filter, "-map", "[o]", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "21", "-r", "60" if slow == 1.0 else rate, "-movflags", "+faststart", mp4])
	var log := []
	var err := OS.execute("ffmpeg", args, log, true)
	print("Film: %s (ffmpeg %d) %s" % [mp4, err, "".join(log).left(600)])
	if err == 0 and not "--bilder" in OS.get_cmdline_user_args():
		for d in dirs:
			for f in DirAccess.get_files_at(d):
				DirAccess.remove_absolute(String(d).path_join(f))
			DirAccess.remove_absolute(d)
