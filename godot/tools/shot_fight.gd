extends SceneTree
## Bildfolgen der Schläge (Auftrag 56): je Schlag ein Kontaktbogen mit zehn Phasen aus der echten Bewegung (kein Standbild einer
## Pose: die Hände laufen mit 60 Schritten je Sekunde, die Kamera geht mit wie im Spiel).
##   xvfb-run -a godot --path godot --rendering-driver vulkan --resolution 960x540 --script tools/shot_fight.gd -- <Ordner> [Optionen]
## --only=jab,cross,hook,upper,heavy,shove,throw,bat,knife,block,run,rest   --gegner (Figur im Bild, der Schlag trifft)
## --aus-ruhe (der Schlag beginnt mit hängenden Händen statt aus der Deckung)   --kreuz   --look=hoodie|tee   --breite=480
## Schreibt fight_<name>.png (2 Reihen zu 5 Bildern, Zeit in Millisekunden im Protokoll).

const DT := 1.0 / 60.0
var hands: Hands
var cam: Camera3D
var head: Node3D
var dummy: Node3D
var landed := false


func _initialize() -> void:
	var out := "/tmp"
	var only := "jab,cross,hook,upper,heavy,shove,bat,knife"
	var foe := false
	var cross := false
	var from_rest := false
	var width := 480
	var look := ""
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--only="):
			only = s.substr(7)
		elif s == "--gegner":
			foe = true
		elif s == "--kreuz":
			cross = true
		elif s == "--aus-ruhe":
			from_rest = true
		elif s.begins_with("--breite="):
			width = int(s.substr(9))
		elif s.begins_with("--look="):
			look = s.substr(7)
		elif not s.begins_with("--"):
			out = s
	_world(foe)
	await process_frame
	if look == "tee":
		hands.set_look({"sleeve_kind": "tee"})
	elif look == "hoodie":
		hands.set_look({"sleeve_kind": "hoodie", "sleeve": Color(0.1, 0.1, 0.12), "cuff": Color(0.15, 0.15, 0.17)})
	hands.strike_contact.connect(func(_k: String, _s: int, _p: float) -> void:
		landed = true
		if foe:
			hands.strike_landed(1.0))
	hands.swing_hit.connect(func(_k: String) -> void:
		if foe:
			hands.swing_landed(1.0))
	for name in only.split(","):
		await _sheet(name, out, from_rest, width, cross)
	quit()


func _world(foe: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.58, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.68)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(35), 0)
	root.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.33, 0.33, 0.35)
	floor_mi.material_override = fm
	root.add_child(floor_mi)
	head = Node3D.new()
	head.position = Vector3(0, 1.68, 0)
	root.add_child(head)
	cam = Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.06
	head.add_child(cam)
	cam.make_current()
	hands = Hands.new()
	cam.add_child(hands)
	if foe:
		var look := PersonLook.roll(104, "civil")
		dummy = PersonModel.instance(look)
		root.add_child(dummy)
		dummy.position = Vector3(0, 0, -0.95)          # Abstand nach dem Schritt in den Schlag
		var ap := dummy.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null and ap.has_animation("Idle"):
			ap.play("Idle")


func _step(n: int, speed := 0.0, phase := 0.0, block := false) -> void:
	for i in n:
		hands.update_motion(DT, speed, phase, block)
	_cam()


func _cam() -> void:
	cam.rotation_degrees = hands.cam_rot
	cam.position = hands.cam_pos


func _sheet(name: String, out: String, from_rest: bool, width: int, cross: bool) -> void:
	hands.set_weapon("")
	hands.punch_t = -1.0
	hands.guard_time = 0.0
	hands.set_charge(0.0)
	_step(200)
	landed = false
	var times: Array = []              # Zeitpunkte (s) der Bilder
	var total := 0.5
	var hit := 0.0
	var weapon := name in ["bat", "knife"]
	if weapon:
		hands.set_weapon(name)
		_step(80)
		if name == "bat":
			for i in 20:
				hands.set_windup(minf(i / 12.0, 1.0))
				_step(1)
			hands.set_windup(0.0)
		total = hands.swing(name)
		hit = total * float(HandsBalance.SWING_HIT_AT[name])
	elif HandFight.has(name):
		if not from_rest:
			hands.guard_time = 99.0
			_step(120)
		if name == "heavy":
			for i in 40:
				hands.set_charge(minf(i / 30.0, 1.0))
				_step(1)
			hands.set_charge(0.0)
		total = hands.punch(int(HandFight.data(name)["side"]), name, 1.0 if name == "heavy" else 0.0)
		hit = HandFight.hit_time(name)
	elif name == "block":
		hands.guard_time = 99.0
		_step(120)
		hit = 0.12
	elif name == "run":
		total = 0.6
	if hit > 0.0:
		times = [0.0, hit * 0.35, hit * 0.62, hit * 0.82, hit, hit + 0.05, hit + 0.1, hit + (total - hit) * 0.4, hit + (total - hit) * 0.62, total]
	else:
		for i in 10:
			times.append(total * i / 9.0)
	var w := width
	var h := int(width * 9.0 / 16.0)
	var sheet := Image.create(w * 5, h * 2, false, Image.FORMAT_RGB8)
	var t := 0.0
	var line := ""
	for i in 10:
		while t < float(times[i]) - 0.0001:
			_step(1, 7.4 if name == "run" else 0.0, t * 11.5, name == "block")
			if name == "block" and t > 0.24 and t < 0.24 + DT:
				hands.block_hit(1.0)
			t += DT
		_cam()
		await process_frame
		await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if cross:
			for d in range(-7, 8):
				for q in 2:
					img.set_pixel(img.get_width() / 2 + d, img.get_height() / 2 + q, Color(1, 0.1, 0.1))
					img.set_pixel(img.get_width() / 2 + q, img.get_height() / 2 + d, Color(1, 0.1, 0.1))
		img.resize(w - 4, h - 4, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, w - 4, h - 4), Vector2i((i % 5) * w + 2, int(i / 5.0) * h + 2))
		line += "%d " % roundi(t * 1000.0)
	sheet.save_png("%s/fight_%s.png" % [out, name])
	print("Bogen ", name, "  Treffer bei ", roundi(hit * 1000.0), " ms, Bilder bei ms: ", line, " Handgelenk über der Grenze: ", hands.wrist_over)
