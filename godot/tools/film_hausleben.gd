extends SceneTree
## Bildfolgen des Systems `hausleben` ohne die Stadt (Auftrag 69): echte Ladenfronten, Himmel, Sonne, sonst nichts. Bewegung in Sekunden.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json GALLIVM_PERF=nopt xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 640x360 --fixed-fps 30 --script res://tools/film_hausleben.gd -- --out=<Ordner> --was=markise [--laden=<Kennung>] [--stunde=11] [--regen=0.4] [--wind=0.3]
##     [--blick=vorn|seite|unten|nah|weit] [--bilder=9] [--schritt=1.6] [--name=<Datei>]

class FakeDay extends Node:
	var hour := 11.0
	var night := 0.0
	var env: Environment
	var running := false


class FakeHud extends Node:
	func toast(t: String, _k := "") -> void:
		print("Hinweis: ", t)


class FakePlayer extends CharacterBody3D:
	var active := true


## So viel vom System der Läden, wie Gitter und Auslagen brauchen: `closed` sagt, ob alles zu hat.
class FakeShops extends Node3D:
	var front: Node
	var kinds := {}
	var closed := false
	var rooms := {}
	func setup(g: Node) -> void:
		front = load("res://scripts/shops/shop_front.gd").new()
		add_child(front)
		front.setup(self, g)
	func current_shop() -> Variant:
		return null
	func all_shops() -> Array:
		return []
	func is_holiday(_d: int) -> bool:
		return false
	func open_def(_d: Dictionary) -> bool:
		return not closed
	func room_ready(_s: String) -> bool:
		return false
	func shop_by_id(_s: String) -> Node:
		return null


class FakeGame extends Node3D:
	var day_night: Node
	var player: Node3D
	var hud: Node
	var systems := {}
	var args := {}
	var peds: Node = null
	var world: Node = null
	var patrol: Node = null
	func player_mode() -> String:
		return ""
	func player_pos() -> Vector3:
		return player.global_position


var opts := {}
var cam: Camera3D
var game: FakeGame
var sys: Node
var out := "/tmp"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = String(opts.get("out", "/tmp"))
	DirAccess.make_dir_recursive_absolute(out)
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://film_hausleben.json"
	gs.autosave_enabled = false
	await process_frame
	_scene()
	await call("_" + String(opts.get("was", "markise")))
	quit()


func _scene() -> void:
	game = FakeGame.new()
	game.day_night = FakeDay.new()
	game.day_night.hour = float(opts.get("stunde", "11"))
	var dark: bool = game.day_night.hour > 19.5 or game.day_night.hour < 6.5
	game.day_night.night = 1.0 if dark else 0.0
	game.hud = FakeHud.new()
	game.player = FakePlayer.new()
	for n: Node in [game.day_night, game.hud, game.player]:
		game.add_child(n)
	root.add_child(game)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.08) if dark else Color(0.55, 0.68, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.8) if dark else Color(0.75, 0.82, 0.95)
	env.ambient_light_energy = 0.25 if dark else 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sonne"
	sun.light_energy = 0.05 if dark else 2.2
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	root.add_child(sun)
	var fronts: Node3D = load("res://scripts/shops/shop_fronts.gd").new()
	fronts.name = "Fronten"
	root.add_child(fronts)
	fronts.open("res://data/shop_fronts.bin")
	load("res://scripts/mats.gd").set_night(game.day_night.night)
	RenderingServer.global_shader_parameter_set("wetter_regen", float(opts.get("regen", "0")))
	RenderingServer.global_shader_parameter_set("wind", Vector3(0.93, 0.37, float(opts.get("wind", "0.15"))))
	var kinds := {}
	for d: Dictionary in load("res://scripts/shops/shop_kinds.gd").shops():
		kinds[String(d["id"])] = load("res://scripts/shops/shop_kinds.gd").def_of(d)
	var shops := FakeShops.new()
	shops.kinds = kinds
	game.add_child(shops)
	game.systems["shops"] = shops
	shops.setup(game)
	if opts.has("platz"):
		var platz := Node.new()
		game.add_child(platz)
		game.systems["platz"] = platz
		load("res://scripts/platz/platz_look.gd").push()
		var pf: Node = load("res://scripts/platz/strasse/fronten.gd").new()
		platz.add_child(pf)
		pf.setup(null)
		pf.apply(true)
		pf.finish()
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	sys = load("res://scripts/hausleben/hausleben_system.gd").new()
	sys.name = "System_hausleben"
	root.add_child(sys)
	sys.setup(game)
	sys.rain = float(opts.get("regen", "0"))
	sys.wind = float(opts.get("wind", "0.15"))


## Boden und Hauswand vor dem Laden, die Sonne schräg von vorn.
func _ground(xf: Transform3D) -> void:
	for e: Array in [[Vector3(40, 0.28, 8), Vector3(0, 0, 4), Color(0.42, 0.41, 0.39)], [Vector3(40, 0.1, 30), Vector3(0, -0.05, 23), Color(0.2, 0.2, 0.21)],
			[Vector3(40, 8, 0.2), Vector3(0, 7.4, 0.02), Color(0.72, 0.66, 0.55)]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = e[0]
		mi.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = e[2]
		mat.roughness = 0.9
		mi.material_override = mat
		mi.transform = xf * Transform3D(Basis.IDENTITY, e[1])
		root.add_child(mi)
	(root.get_node("Sonne") as Node3D).global_transform.basis = Basis.looking_at(xf.basis * Vector3(-0.45, -0.75, -0.6))


func _view(xf: Transform3D, a: float, b: float) -> void:
	var mid := (a + b) * 0.5
	var v: Array = {"halb": [Vector3(b + 0.6, 1.65, 3.6), Vector3(mid + 0.2, 1.5, 0.2)], "vorn": [Vector3(mid - 2.2, 1.7, 7.5), Vector3(mid, 1.9, 0)], "seite": [Vector3(b + 2.6, 1.7, 3.4), Vector3(mid + 0.6, 2.0, 0.6)],
			"unten": [Vector3(mid + 0.8, 1.55, 1.9), Vector3(mid - 1.2, 2.75, 0.4)], "nah": [Vector3(b - 0.9, 1.75, 2.9), Vector3(b - 0.7, 2.35, 0.6)], "weit": [Vector3(mid - 9.0, 1.7, 26.0), Vector3(mid, 3.0, 0)],
			"ende": [Vector3(b + 1.2, 2.5, 1.9), Vector3(b - 0.8, 2.5, 0.5)], "kurbel": [Vector3(b + 1.9, 1.6, 2.6), Vector3(b - 0.1, 1.6, 0.5)]}[opts.get("blick", "vorn")]
	cam.look_at_from_position(xf * (v[0] as Vector3), xf * (v[1] as Vector3))
	game.player.global_position = xf * Vector3(mid, 0.14, 6.0)


func _wait(sec: float) -> void:
	for i in int(sec * 30.0):
		await process_frame


## `n` Bilder im Abstand von `step` Sekunden in einem Bogen.
func _strip(label: String, n: int, step: float, each := Callable()) -> void:
	var size := root.size
	var cols := 3 if n > 4 else 2 if n > 1 else 1
	var sheet := Image.create(size.x * cols, size.y * ceili(float(n) / cols), false, Image.FORMAT_RGB8)
	for k in n:
		if each.is_valid():
			each.call(k)
		RenderingServer.render_loop_enabled = false
		await _wait(step)
		sheet.blit_rect(_shot(), Rect2i(Vector2i.ZERO, size), Vector2i(size.x * (k % cols), size.y * (k / cols)))
	RenderingServer.render_loop_enabled = true
	var path := "%s/%s.png" % [out, opts.get("name", label)]
	sheet.save_png(path)
	print("Bild ", path)


func _shot() -> Image:
	cam.force_update_transform()
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _markise() -> void:
	var parts: Node = sys.part("markisen")
	var m: Object = parts.by_key.get(String(opts.get("laden", "")), parts.list[2])
	_ground(m.xf)
	_view(m.xf, m.a, m.b)
	root.get_node("Fronten").load_near(m.xf.origin)
	for i in 400:
		await process_frame
		if m.node != null:
			break
	print("Laden ", m.key, " Kurbel ", m.crank, " Breite ", m.b - m.a, " weg ", m.out)
	m.force = float(opts.get("von", "0"))
	m.force_until = 1e9
	m.goal = m.force
	parts._snap(m)
	await _wait(0.6)
	if opts.has("loecher"):
		m.holes = [[m.a + 1.0, 0.5, 0.022, 0.0], [m.a + 1.6, 0.8, 0.05, 0.0]]
		parts._set_holes(m)
	if opts.has("nach"):
		m.force = float(opts["nach"])
		parts.send(m, m.force)
	if opts.has("spur"):
		for i in 6:
			await _wait(0.5)
			print("weg ", m.out, " ziel ", m.goal, " tempo ", m.speed, " besetzt ", m.manned, " Teile ", parts.stats, " Netz ", m.node)
	if opts.has("blicke"):                     # mehrere Blicke auf denselben Stand in einem Bogen
		var all := String(opts["blicke"]).split(",")
		await _strip("markise", all.size(), float(opts.get("schritt", "0.2")), func(k: int) -> void:
			opts["blick"] = all[k]
			_view(m.xf, m.a, m.b))
		return
	await _strip("markise_" + String(opts.get("blick", "vorn")), int(opts.get("bilder", "9")), float(opts.get("schritt", "1.6")))


## Rollgitter: `--von=0|1` steht es am Anfang, `--nach=0|1` dahin läuft es.
func _gitter() -> void:
	var g: Node = sys.part("gitter")
	var key := String(opts.get("laden", "bonnerstr-13-cafe"))
	var e: Dictionary = g._front._list.filter(func(q: Dictionary) -> bool: return q["key"] == key)[0]
	var it: Dictionary = g._front.fronts.item(key)
	var xf := Transform3D(Basis(Vector3.UP, float(it["yaw"])), Vector3(float(it["x"]), 0, float(it["z"])))
	_ground(xf)
	_view(xf, -float(it["w"]) * 0.5, float(it["w"]) * 0.5)
	root.get_node("Fronten").load_near(xf.origin)
	game.systems["shops"].closed = true
	g._front.update_all()
	g._front.finish()
	await _wait(1.0)
	var s: Dictionary = g.states[key]
	s["by_hand"] = opts.has("hand")
	s["open"] = float(opts.get("von", "0"))
	s["goal"] = float(opts.get("nach", "1"))
	g.moving.append(s)
	print("Gitter ", key, " ", e["kind_def"].get("open", ""))
	await _strip("gitter", int(opts.get("bilder", "6")), float(opts.get("schritt", "1.5")))
	print("Stand ", s["open"], " ", s["shake"])
