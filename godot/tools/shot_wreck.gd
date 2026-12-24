extends SceneTree
## Umgefahrenes ohne die Stadt, in Sekunden (Auftrag 65): Bildfolge vom Aufprall und der Stumpf bzw. das Wrack aus der Nähe.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 640x360 --fixed-fps 60 \
##     --script tools/shot_wreck.gd -- --out=<Ordner> --was=lantern,sign,litter,mailbox,scooter,bike,moped,bin240 --kmh=15,40,80 [--schritt=6] [--nacht=1] [--wagen=limousine]
## Jeder Fall: `<art>_<km/h>.png` (neun Bilder) und `<art>_<km/h>_nah.png`.

const POLES := ["lantern", "sign", "litter", "litter_park", "mailbox"]
const FRONT := ["parasol", "parasol_zu", "board", "clothes", "socks", "papers", "flowers", "bargain", "stack", "fruit", "crates"]      # vor den Läden (Auftrag 66)
var opts := {}
var cam: Camera3D
var out := "/tmp"
var game: Node3D
var sys: Node
var night := false


class FakeGame extends Node3D:
	var world: Node3D
	var riding: Node = null
	var systems := {}
	var physprops: Node = null
	var eye := Vector3.ZERO
	func player_pos() -> Vector3:
		return eye


class FakeSystem extends Node3D:
	var fx: Node3D
	var masts: Node3D
	var run_over: Node3D
	var loose: Array = []
	func _loosen_own(_w: Node) -> void:
		pass


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = String(opts.get("out", "/tmp"))
	night = opts.has("nacht")
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://shot_wreck.json"
	gs.autosave_enabled = false
	await process_frame
	_scene()
	load("res://scripts/finds/finds_models.gd").load_all()
	game = FakeGame.new()
	game.world = Node3D.new()
	var props := Node3D.new()
	props.name = "Props"
	game.world.add_child(props)
	game.add_child(game.world)
	root.add_child(game)
	sys = FakeSystem.new()
	game.add_child(sys)
	for e: Array in [["fx", "wreck_fx"], ["masts", "poles"], ["run_over", "run_over"]]:
		var n: Node = load("res://scripts/obstacles/%s.gd" % e[1]).new()
		sys.set(e[0], n)
		sys.add_child(n)
	sys.masts.setup(game, sys.fx)
	sys.run_over.setup(game, sys)
	var i := 0
	for what: String in String(opts.get("was", "lantern,scooter")).split(","):
		for kmh: String in String(opts.get("kmh", "15,40,80")).split(","):
			await _case(what, float(kmh), Vector3(0, 0, 900.0 - 90.0 * i))
			i += 1
	quit()


func _case(what: String, kmh: float, at: Vector3) -> void:
	var thing: Node3D = null
	if what in POLES:
		thing = _pole(what, at)
	elif what in ["scooter", "bike", "moped", "motorbike"]:
		var w = load("res://scripts/two_wheeler.gd").new()
		w.setup(what)
		w.set_physics_process(false)
		w.collision_layer = 0
		w.collision_mask = 0
		thing = load("res://scripts/riders/fallen_bike.gd").new()
		game.world.add_child(thing)
		thing.stand(w, what, Transform3D(Basis(Vector3.UP, float(opts.get("quer", "1.2"))), at))
	elif what in FRONT:
		thing = _front(what, at)
	var speed := kmh / 3.6
	game.eye = at
	var v = load("res://scripts/vehicle.gd").new()
	v.setup(String(opts.get("wagen", "limousine")), Color(0.14, 0.26, 0.42))
	root.add_child(v)
	v.place(Transform3D(Basis.IDENTITY, at + Vector3(float(opts.get("versatz", "0")), 0, v.size.z * 0.5 + 1.0 + speed * 0.25)), Vector3(0, 0, -speed))
	v.set_driver(true)
	cam.make_current()
	var far := 8.5 if what == "lantern" or what.begins_with("parasol") else 6.0
	cam.look_at_from_position(at + Vector3(far, far * 0.32, 2.0), at + Vector3(0, 1.5 if what == "lantern" else 0.6, -1.8))
	var size := root.size
	var strip := Image.create(size.x * 3, size.y * 3, false, Image.FORMAT_RGB8)
	var step := int(opts.get("schritt", "6"))
	var k := 0
	var on := false
	RenderingServer.render_loop_enabled = false
	for i in 900:
		v.test_input = Vector2(1.0 if v.forward_speed() < speed else 0.0, 0.0)
		sys.masts.before_car(v, v.global_position, Vector3.FORWARD, maxf(v.linear_velocity.length(), 0.01), v.size.z * 0.5, v.size.x * 0.5, 1.0 / 60.0)
		sys.masts.press(v, 1.0 / 60.0)
		sys.run_over.tick(v, 1.0 / 60.0)
		sys.masts.tick(1.0 / 60.0)
		await physics_frame
		if opts.has("spur") and i < 60:
			print(i, " z ", snappedf(v.global_position.z - at.z, 0.01), " Schaden ", snappedf(v.damage, 0.1), " Ding ", thing.global_position - at if is_instance_valid(thing) else null, " ", sys.run_over.stats["hits"])
		if v.global_position.z - v.size.z * 0.5 < at.z + 0.4:
			on = true
		if on and i % step == 0:
			cam.make_current()
			strip.blit_rect(await _shot(), Rect2i(Vector2i.ZERO, size), Vector2i(size.x * (k % 3), size.y * (k / 3)))
			k += 1
			if k == 9:
				break
	strip.save_png("%s/%s_%d.png" % [out, what, int(kmh)])
	for i in 120:
		sys.run_over.tick(null, 1.0 / 60.0)
		sys.masts.tick(1.0 / 60.0)
		await physics_frame
	var focus := at
	if what not in POLES and is_instance_valid(thing):
		focus = thing.global_position
	cam.look_at_from_position(focus + Vector3(1.5, 1.1, 1.3), focus + Vector3(0, 0.2, 0))
	(await _shot()).save_png("%s/%s_%d_nah.png" % [out, what, int(kmh)])
	if not sys.masts.broken.is_empty():
		var top: Node3D = sys.masts.broken[-1]["body"]
		var mid: Vector3 = top.global_transform * (sys.masts.broken[-1]["box"] as AABB).get_center()
		cam.look_at_from_position(mid + Vector3(4.5, 2.6, 3.0), mid)
		(await _shot()).save_png("%s/%s_%d_liegt.png" % [out, what, int(kmh)])
	print("Bild ", what, " ", kmh, " Schaden ", snappedf(v.damage, 0.1), " ", sys.run_over.stats, " ", Time.get_ticks_msec())
	RenderingServer.render_loop_enabled = true
	v.queue_free()


## Schirm oder Ständer aus den echten Ladenfronten, als Körper wie im Spiel (`FrontThings`).
func _front(what: String, at: Vector3) -> Node3D:
	if game.physprops == null:
		var shops: Node3D = load("res://scripts/shops/shop_fronts.gd").new()
		root.add_child(shops)
		shops.position.y = -500.0
		shops.open("res://data/shop_fronts.bin")
		shops.load_all()
		var props: Node = load("res://scripts/phys_props.gd").new()
		var crate: Mesh = load("res://scripts/shops/front_models.gd").mesh("fruitcrate")
		props._meshes["fruitcrate"] = {"mesh": crate, "aabb": crate.get_aabb(), "front": true}
		props.set_physics_process(false)
		game.add_child(props)
		game.physprops = props
		var ft: Node = load("res://scripts/obstacles/front_things.gd").new()
		sys.add_child(ft)
		ft.setup(game, sys)
		ft.set_physics_process(false)
		sys.set_meta("vorn", ft)
	var things: Node = sys.get_meta("vorn")
	var before: int = things.loose.size()
	if what.begins_with("parasol"):
		for p: Dictionary in things.shops.parasols:
			if p["open"] == (what == "parasol") and not p["hidden"]:
				things.loosen_parasol(p)
				break
	else:
		for it: Dictionary in things.shops.items:
			if it.get("goods") is Dictionary:
				var s: Array = it["goods"]["solid"][0]
				if things.stand_kind(Vector3(s[3], s[4], s[5])) == what:
					var part: Node3D = things.shops.part(it["key"], "goods")
					things.shops.add_child(part)
					things._loosen_goods(part.get_child(0), 0, what)
					break
	if things.loose.size() == before:
		return null
	var b: Node3D = things.loose[-1]["body"]
	b.global_transform = Transform3D(Basis(Vector3.UP, 1.2 if not what.begins_with("parasol") else 0.3), at)
	return b


func _shot() -> Image:
	cam.force_update_transform()
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _pole(kind: String, at: Vector3) -> Node3D:
	var mi := MeshInstance3D.new()
	var mats = load("res://scripts/mats.gd")
	if kind == "sign":
		var st := SurfaceTool.new()
		var rod := CylinderMesh.new()
		rod.height = 2.6
		rod.top_radius = 0.03
		rod.bottom_radius = 0.03
		rod.radial_segments = 8
		st.append_from(rod, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)))
		var plate := BoxMesh.new()
		plate.size = Vector3(0.6, 0.6, 0.02)
		st.append_from(plate, 0, Transform3D(Basis.IDENTITY, Vector3(0, 2.3, 0.05)))
		mi.mesh = st.commit()
	else:
		var lib: Node = (load("res://assets/props/furniture.glb") as PackedScene).instantiate()
		for ch: MeshInstance3D in lib.find_children("*", "MeshInstance3D", true, false):
			if ch.name == kind or (kind == "lantern" and ch.name == "lantern_arc"):
				var mesh := ch.mesh.duplicate() as ArrayMesh
				for k in mesh.get_surface_count():
					var m := mesh.surface_get_material(k) as StandardMaterial3D
					if m != null and not m.emission_enabled and m.resource_name not in ["glass", "pane", "light"]:
						mesh.surface_set_material(k, mats.prop_from(m))
				mi.mesh = mesh
		lib.free()
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.12
	cyl.height = 3.0
	cs.shape = cyl
	cs.position.y = 1.5
	body.add_child(cs)
	mi.add_child(body)
	game.world.add_child(mi)
	mi.global_position = at
	sys.masts.add({"kind": kind, "pos": at, "xf": mi.global_transform, "r": 0.12, "down": false, "node": mi})
	return mi


func _scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.03, 0.04, 0.09) if night else Color(0.28, 0.42, 0.62)
	psm.sky_horizon_color = Color(0.10, 0.10, 0.16) if night else Color(0.72, 0.74, 0.76)
	psm.ground_bottom_color = Color(0.1, 0.1, 0.1)
	psm.ground_horizon_color = psm.sky_horizon_color
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(50), 0)
	sun.light_energy = 0.12 if night else 1.35
	sun.light_color = Color(1.0, 0.94, 0.85)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 2, 4000)
	cs.shape = box
	cs.position.y = -1.0
	ground.add_child(cs)
	var fm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 4000)
	fm.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.36, 0.36, 0.37)
	fmat.roughness = 0.9
	fm.material_override = fmat
	ground.add_child(fm)
	root.add_child(ground)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.fov = 50.0
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	load("res://scripts/mats.gd").set_night(1.0 if night else 0.0)
