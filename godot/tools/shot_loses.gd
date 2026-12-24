extends SceneTree
## Bilder der Wurfdinge ohne die Stadt (Auftrag 69, docs/loses.md):
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan \
##     --resolution 480x360 --fixed-fps 60 --script tools/shot_loses.gd -- --out=<Ordner> [--was=hand,boden,flecken,leute,kiste] [--dinge=egg,ball]
## `hand`: jedes Ding in der Hand des Spielers (eine Tafel), `boden`: alle Dinge nebeneinander, `flecken`: was sie hinterlassen, am Boden und an der Wand,
## `leute`: Flyerverteilung und jemand, der gerade einen Flyer bekommen hat.

var opts := {}
var cam: Camera3D
var stage: Node3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	_scene()
	for w: String in String(opts.get("was", "hand,boden,flecken")).split(","):
		await call("_" + w)
	quit()


func _list() -> Array:
	return String(opts["dinge"]).split(",") if opts.has("dinge") else ThrowList.ITEMS.keys()


func _scene() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.67, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.78)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	stage.add_child(sun)
	for d: Array in [[Vector3(8, 0.1, 8), Vector3(0, -0.05, 0), Color(0.36, 0.36, 0.37)], [Vector3(8, 4, 0.1), Vector3(0, 2, -1.6), Color(0.72, 0.68, 0.6)]]:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = d[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = d[2]
		m.roughness = 0.95
		b.material = m
		mi.mesh = b
		mi.position = d[1]
		stage.add_child(mi)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.02
	stage.add_child(cam)
	cam.make_current()


func _grab(name_: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [opts["out"], name_], 0.9)


func _hand() -> void:
	HandStyle.use("echt")
	cam.global_position = Vector3(0, 1.65, 1.5)
	cam.rotation_degrees = Vector3(-8, 0, 0)
	var hands := Hands.new()
	cam.add_child(hands)
	await process_frame
	await process_frame
	for kind: String in _list():
		var node := Node3D.new()
		node.add_child((load("res://scripts/actions/throwable.gd") as GDScript).view_of(kind, 1))
		hands.stop_carry()
		var ok := hands.start_carry(kind, node, CarryBalance.raw_shapes(ThrowList.grip_shapes(kind)), {"r": ThrowList.grip(kind)}, ThrowList.held(kind))
		for k in 70:
			hands.carry_grab = minf(k * 0.05, 1.0)
			hands.update_motion(0.016, 0.0, 0.0, false)
		assert(ok)
		await _grab("hand_" + kind)
	hands.queue_free()


func _boden() -> void:
	var i := 0
	var group := Node3D.new()
	stage.add_child(group)
	for kind: String in _list():
		var v := Node3D.new()
		v.add_child((load("res://scripts/actions/throwable.gd") as GDScript).view_of(kind, i))
		group.add_child(v)
		v.position = Vector3(-0.75 + (i % 8) * 0.21, 0, -0.3 + floorf(i / 8.0) * 0.24)
		v.rotation.y = 0.5
		i += 1
	cam.fov = 45.0
	cam.global_position = Vector3(0, 0.85, 1.35)
	cam.look_at(Vector3(0, 0.03, 0.05))
	await _grab("boden")
	group.queue_free()


## Kisten vor den Läden mit ihrer Ware (`LooseLots`)
func _kiste() -> void:
	var Lots: GDScript = load("res://scripts/loses/lots.gd")
	var Thing: GDScript = load("res://scripts/actions/throwable.gd")
	ShopModels.warm()
	var kinds := ["egg", "tomato", "bread", "onion", "banana", "yogurt", "milk", "pickles"]
	for i in kinds.size():
		var at := Vector3((i % 4 - 1.5) * 0.75, 0.0, 0.5 * floorf(i / 4.0))
		var mi := MeshInstance3D.new()
		mi.mesh = ShopModels.dressed("klappkiste")
		mi.scale = Lots.get("CRATE_SCALE")
		mi.position = at
		stage.add_child(mi)
		for k in 5 if i < 5 else 3:
			var slot: Vector2 = (Lots.get("CRATE_SLOTS") as Array)[k]
			var t: Node3D = Thing.call("create", kinds[i], k)
			t.set("freeze", true)
			stage.add_child(t)
			t.global_position = at + Vector3(slot.x, float(Lots.get("CRATE_FLOOR")) + 0.04, slot.y)
	cam.fov = 50.0
	cam.look_at_from_position(Vector3(0.6, 1.5, 2.3), Vector3(0, 0.05, 0.25))
	await _grab("kiste")


func _leute() -> void:
	var PedC: GDScript = load("res://scripts/pedestrian.gd")
	var Fly: GDScript = load("res://scripts/loses/flyer_man.gd")
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	stage.add_child(ground)
	var peds: Array = []
	for i in 3:
		var p: Node3D = PedC.new()
		stage.add_child(p)
		p.call("setup", [6941, 6943, 211][i], {}, "civil")
		p.global_position = Vector3((i - 1) * 1.1, 0.05, 0)
		p.set("look_yaw", deg_to_rad(25.0))
		p.set("stand_yaw", deg_to_rad(25.0))
		p.call("begin_act", "idle")
		p.set("act_time", 1.0e9)
		p.set("stand_timer", 1.0e9)
		peds.append(p)
	for i in 2:
		peds[i].layers.set_arm("off", "flyer_stack")
		Fly.call("fill_stack", Fly.call("_hand", peds[i], false), 1)
	peds[1].layers.set_arm("main", "flyer_offer")
	(Fly.call("_hand", peds[1], true) as Node3D).add_child(LosesModels.sheet("flyer", 1))
	peds[2].layers.set_arm("main", "coffee_hold")
	(Fly.call("_hand", peds[2], true) as Node3D).add_child(LosesModels.sheet("flyer", 1))
	cam.fov = 40.0
	for k in 2:
		cam.look_at_from_position(Vector3([0.0, 1.6][k], 1.5, [3.4, 2.4][k]), Vector3(0, 1.05, 0))
		for i in 50:
			await physics_frame
		await _grab("leute_%d" % k)


func _flecken() -> void:
	var fake := Node.new()
	fake.set_script(_fake())
	root.add_child(fake)
	var s: Node3D = load("res://scripts/loses/splats.gd").new()
	stage.add_child(s)
	s.setup(fake)
	var i := 0
	for kind: String in ThrowList.MESS:
		var row: Dictionary = ThrowList.MESS[kind]
		var tint := ThrowList.PAINTS[i % ThrowList.PAINTS.size()] as Color
		for wall in 2:
			if wall == 1 and bool(row.get("floor", false)):
				continue
			var p := Vector3(-1.75 + (i % 8) * 0.5, 0.0, -0.3 + floorf(i / 8.0) * 0.7) if wall == 0 else Vector3(-1.75 + (i % 8) * 0.5, 1.9 - floorf(i / 8.0) * 0.8, -1.55)
			s.put(kind, p, Vector3.UP if wall == 0 else Vector3.BACK, tint if kind == "farbe" else row["color"], tint.lightened(0.1) if kind == "farbe" else row["core"], null, row)
		i += 1
	for e in s.list:
		e.age = 6.0
	s.tick(0.3)
	cam.fov = 60.0
	cam.global_position = Vector3(0, 1.5, 1.9)
	cam.look_at(Vector3(0, 0.75, -1.0))
	await _grab("flecken")
	s.queue_free()


func _fake() -> GDScript:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar parts := {}\nfunc player_pos() -> Vector3:\n\treturn Vector3.ZERO\n"
	g.reload()
	return g
