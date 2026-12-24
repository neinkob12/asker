extends SceneTree
## Bildfolgen der Schläge aus Aufnahmen (Auftrag 67): eine Zeile je Aufnahme, zwölf Zeitpunkte um den Treffer, alt oder neu.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 480x270 --script tools/shot_punch.gd -- \
##     --out=/ordner/bogen.png --haende=echt [--nur=jab,over,hook:0,upper:2] [--alt] [--ohne] [--serie=jab,over,hook] [--breite=300] [--film=/ordner]
## `hook:1` = zweite Aufnahme dieser Art, `:l`/`:r` am Ende erzwingt die Hand. `--ohne`: schlägt ins Leere. `--serie`: mehrere Schläge nacheinander.
## `block` als Art zeigt die Deckung mit zwei abgefangenen Schlägen. `--film`: jedes Bild (60/s) einzeln als JPG in den Ordner, für ffmpeg. `--fps=30` rechnet mit anderem Takt.

const PersonLookRef := preload("res://scripts/person_look.gd")
const AT := [-0.2, -0.13, -0.09, -0.06, -0.035, -0.017, 0.0, 0.035, 0.08, 0.15, 0.25, 0.4]
var dt := 1.0 / 60.0
var hands: Hands
var cam: Camera3D
var foe: Node3D
var hits := true
var film := ""
var shots := 0


func opt(key: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--" + key + "="):
			return String(a).substr(key.length() + 3)
	return fallback


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	HandBox.force(not args.has("--alt"))
	hits = not args.has("--ohne")
	film = opt("film")
	dt = 1.0 / float(opt("fps", "60"))
	_world()
	await process_frame
	if opt("look", "") == "tee":
		hands.set_look({"sleeve_kind": "tee"})
	hands.strike_contact.connect(func(_k: String, _s: int, _p: float) -> void:
		if hits:
			hands.strike_landed(1.0))
	hands.variation = false
	var w := int(opt("breite", "300"))
	var h := w * 9 / 16
	if opt("serie") != "":
		await _series(opt("serie").split(","), w, h)
		quit()
		return
	if opt("nah") != "":                          # große Einzelbilder: Deckung und Treffer
		w = int(opt("nah"))
		h = w * 9 / 16
	var list := opt("nur", "jab,over,hook").split(",")
	var sheet := Image.create(w * AT.size(), h * list.size(), false, Image.FORMAT_RGB8)
	for r in list.size():
		var p := list[r].split(":")
		var side := 0 if p.has("l") else (1 if p.has("r") else -1)
		await _row(p[0], int(p[1]) if p.size() > 1 and p[1].is_valid_int() else 0, side, sheet, r, w, h)
	sheet.save_png(opt("out", "/tmp/bogen.png"))
	quit()


func _world() -> void:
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
	for i in 14:                                   # Kacheln und Pfosten: Man sieht, wie sich der Kopf bewegt
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 2.6, 0.3) if i < 12 else Vector3(40, 0.02, 40)
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color.from_hsv(0.07 * i, 0.25, 0.5) if i < 12 else Color(0.33, 0.33, 0.35)
		mi.material_override = m
		mi.position = Vector3(-3.0 if i % 2 == 0 else 3.0, 1.3, -2.0 - i * 1.2) if i < 12 else Vector3.ZERO
		root.add_child(mi)
	var head := Node3D.new()
	head.position = Vector3(0, 1.68, 0)
	root.add_child(head)
	cam = Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.06
	head.add_child(cam)
	cam.make_current()
	hands = Hands.new()
	cam.add_child(hands)
	foe = PersonModel.instance(PersonLookRef.roll(104, "civil"))
	root.add_child(foe)
	foe.position = Vector3(0, 0, -0.95)
	var ap := foe.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation("Idle"):
		ap.play("Idle")


func _step(n: int) -> void:
	for i in n:
		hands.update_motion(dt, 0.0, 0.0, false)
	cam.rotation_degrees = hands.cam_rot
	cam.position = hands.cam_pos


func _grab(w: int, h: int) -> Image:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if film != "":
		img.save_jpg("%s/%05d.jpg" % [film, shots], 0.92)
		shots += 1
	img.resize(w - 2, h - 2, Image.INTERPOLATE_LANCZOS)
	return img


func _start(kind: String, n: int, side: int) -> void:
	var s := side if side >= 0 else int(HandFight.data(kind)["side"])
	if hands.box != null and HandBox.has(kind) and side < 0:
		s = int(HandBox._head["clips"][HandBox._kinds[kind][n % HandBox.count(kind)]]["side"])
	hands.punch(s, kind)
	if hands.box != null and HandBox.has(kind):
		hands.box.strike(kind, s, null, n)


## Block: Deckung hoch, zwei Schläge darauf, wieder herunter
func _block_row(sheet: Image, r: int, w: int, h: int) -> void:
	hands.guard_time = 99.0
	for i in 60:
		hands.update_motion(dt, 0.0, 0.0, false)
	for i in AT.size():
		if i == 5 or i == 9:
			hands.block_hit(1.0)
		for k in 3 if i < 11 else 20:
			hands.update_motion(dt, 0.0, 0.0, i < 10)
		_step(0)
		sheet.blit_rect(await _grab(w, h), Rect2i(0, 0, w - 2, h - 2), Vector2i(i * w, r * h))


func _row(kind: String, n: int, side: int, sheet: Image, r: int, w: int, h: int) -> void:
	if kind == "block":
		await _block_row(sheet, r, w, h)
		return
	hands.punch_t = -1.0
	hands.guard_time = 99.0
	_step(90)
	var hit := HandFight.hit_time(kind)
	var t := 0.0
	_start(kind, n, side)
	for i in AT.size():
		var to := maxf(hit + float(AT[i]), 0.0)
		while t < to - 0.001:
			_step(1)
			t += dt
		_step(0)
		var img := await _grab(w, h)
		sheet.blit_rect(img, Rect2i(0, 0, w - 2, h - 2), Vector2i(i * w, r * h))


## Schläge nacheinander, jeder beginnt 0,16 s nach dem Treffer des letzten (so schnell, wie das Spiel es zulässt)
func _series(kinds: PackedStringArray, w: int, h: int) -> void:
	hands.guard_time = 99.0
	_step(60)
	var imgs: Array[Image] = []
	var due := 0.3
	var t := 0.0
	var n := 0
	var end := 99.0
	while t < end:
		if n < kinds.size() and t >= due:
			var p := kinds[n].split(":")
			_start(p[0], int(p[1]) if p.size() > 1 else 0, -1)
			due = t + HandFight.hit_time(p[0]) + float(opt("abstand", "0.16"))
			n += 1
			if n == kinds.size():
				end = t + 1.0
		_step(1)
		t += dt
		if film != "" or imgs.size() < 120:
			imgs.append(await _grab(w, h))
	var cols := 10
	var every := maxi(1, int(float(opt("jedes", "2"))))
	var pick: Array[Image] = []
	for i in imgs.size():
		if i % every == 0:
			pick.append(imgs[i])
	var sheet := Image.create(w * cols, h * ceili(pick.size() / float(cols)), false, Image.FORMAT_RGB8)
	for i in pick.size():
		sheet.blit_rect(pick[i], Rect2i(0, 0, w - 2, h - 2), Vector2i(i % cols * w, i / cols * h))
	sheet.save_png(opt("out", "/tmp/bogen.png"))
