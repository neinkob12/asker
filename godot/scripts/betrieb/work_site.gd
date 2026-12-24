extends WorkJob
## Eine kleine Baustelle auf drei Parkplätzen (Auftrag 69): Baken mit Lampen, Bauzaun zum Gehweg, Grube, Aushub, Mini-Bagger. Werktags sitzt einer im Bagger
## und hebt aus, der andere schaufelt nach; nachts blinken nur die Lampen. Baken und Zaun sind lose Körper: Wer hineinfährt, räumt sie ab.

const Kit := preload("res://scripts/betrieb/betrieb_kit.gd")
const Rows := preload("res://scripts/betrieb/parked_rows.gd")
const W := preload("res://scripts/betrieb/works_balance.gd")

var works: Node
var row: Array = []
var root: Node3D                         # Mitte der Baustelle, +X zum Gehweg, −Z Fahrtrichtung
var kerb := 1.0                          # +1: Gehweg liegt auf +X
var lamps: Array = []                    # {node, light, phase}
var solids: Array = []                   # lose Körper {body, xf}
var up := false                          # aufgebaut
var working := false
var dig := {}                            # Teile des Baggers
var dig_t := 0.0
var driver: Pedestrian
var seat := {}
var shovel: Node3D
var shovel_t := 0.0
var time := 0.0
var _hum: AudioStreamPlayer3D
var _said := 0.0
var _fled := -999.0
var _todo: Array = []


func open(w: Node, cars: Array) -> void:
	works = w
	sys = w.sys
	world = w
	row = cars
	var a := (row[0] as Node3D).global_transform
	var b := (row[-1] as Node3D).global_transform
	root = Node3D.new()
	root.name = "Baustelle"
	w.add_child(root)
	root.global_transform = Transform3D(a.basis.orthonormalized(), (a.origin + b.origin) * 0.5)


func at(p: Vector3) -> Vector3:
	return root.global_transform * Vector3(p.x * kerb, p.y, p.z)


func near(d: float) -> bool:
	return root.global_position.distance_to(sys.player_pos()) < d


# ------------------------------------------------------------------------------------------------------ Aufbauen und abräumen

## `now`: alles in einem Bild (Testmenü, Prüfung), sonst zwei Teile je Bild.
func build(now := true) -> void:
	up = true
	_todo = W.PIECES.duplicate()
	for c: StaticBody3D in row:
		if Rows.usable(c):
			Rows.hold_out(sys.game.world, c)
	var l := ground(root.global_transform * Vector3(-1.9, 0, 0))
	var r := ground(root.global_transform * Vector3(1.9, 0, 0))
	kerb = 1.0 if r >= l else -1.0
	WalkBlocks.put("baustelle_%d" % get_instance_id(), [WalkBlocks.from_box(root.global_transform, AABB(Vector3(-1.0, 0, -W.HALF), Vector3(2.0, 1.5, W.HALF * 2.0)))])
	while now and not _todo.is_empty():
		_some(4)


func _some(count: int) -> void:
	for k in mini(count, _todo.size()):
		var p: Array = _todo.pop_front()
		var n: String = p[0]
		var here := at(p[1])
		here.y = ground(here)
		var xf := Transform3D(root.global_basis * Basis(Vector3.UP, deg_to_rad(float(p[2]))), here)
		if W.LOOSE.has(n):
			var s: Dictionary = W.LOOSE[n]
			var body := Kit.loose(String(s["kind"]), n, xf, float(s["mass"]))
			works.add_child(body)
			body.global_transform = xf
			body.sleeping = true
			solids.append(body)
			if n == "Bake":
				_lamp(body)
			continue
		var mi := Kit.make(n, 110.0)
		root.add_child(mi)
		mi.global_transform = xf
		if n in ["Grube"]:
			mi.position.y += 0.015
			continue
		var st := StaticBody3D.new()
		st.collision_layer = 1
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var bb := mi.mesh.get_aabb()
		box.size = bb.size * 0.92
		cs.shape = box
		cs.position = bb.get_center()
		st.add_child(cs)
		mi.add_child(st)
	if _todo.is_empty() and dig.is_empty():
		_build_digger()


func _lamp(body: Node3D) -> void:
	var m := Kit.make("Baulampe", 160.0)
	m.position = Vector3(0, 1.197, 0)
	body.add_child(m)
	var glow := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	glow.mesh = q
	glow.material_override = works.glow
	glow.position = Vector3(0, 1.197 + 0.195, 0)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = 220.0
	glow.visible = false
	body.add_child(glow)
	var light: OmniLight3D = null
	if lamps.size() % 3 == 0:                            # jede dritte leuchtet wirklich, der Rest ist nur Schein
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.14)
		light.omni_range = 4.0
		light.light_energy = 0.0
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 28.0
		light.distance_fade_length = 10.0
		light.position = glow.position
		body.add_child(light)
	lamps.append({"glow": glow, "light": light, "phase": lamps.size() * 0.37})


func _build_digger() -> void:
	var base := Kit.make("BG_Unterwagen", 130.0)
	root.add_child(base)
	var p := at(W.DIGGER)
	p.y = ground(p)
	base.global_transform = Transform3D(root.global_basis * Basis(Vector3.UP, PI), p)      # schaut zur Grube
	var parts := {"BG_Unterwagen": base}
	for n: String in ["BG_Oberwagen", "BG_Ausleger", "BG_Stiel", "BG_Loeffel", "BG_Zylinder", "BG_Kolben"]:
		var d: Dictionary = Kit.data("bagger")[n]
		var m := Kit.make(n, 130.0)
		(parts[d["im_teil"]] as Node3D).add_child(m)
		m.position = Kit.point("bagger", n + "/drehpunkt")
		parts[n] = m
	dig = parts
	var st := StaticBody3D.new()
	st.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 1.5, 1.5)
	cs.shape = box
	cs.position = Vector3(0, 0.75, 0.1)
	st.add_child(cs)
	base.add_child(st)
	_pose_digger(0.0)


func strike() -> void:
	stop_work()
	WalkBlocks.drop("baustelle_%d" % get_instance_id())
	for b: Variant in solids:
		if is_instance_valid(b):
			(b as Node).queue_free()
	solids.clear()
	_todo.clear()
	dig = {}
	lamps.clear()
	for c: Variant in row:
		Rows.put_back(c)
	if is_instance_valid(root):
		root.queue_free()
	up = false


# ------------------------------------------------------------------------------------------------------ Bagger

## Haltungen aus den Daten: Ausleger, Stiel, Löffel in Grad, Drehung des Oberwagens
static func dig_pose(t: float) -> Array:
	var keys: Array = W.DIG
	var u := fposmod(t, W.DIG_TIME)
	for i in keys.size():
		var a: Array = keys[i]
		var b: Array = keys[(i + 1) % keys.size()]
		var end: float = b[0] if i + 1 < keys.size() else W.DIG_TIME
		if u <= end:
			var k := PoseLib.smooth01((u - float(a[0])) / maxf(end - float(a[0]), 0.01))
			return [lerpf(a[1], b[1], k), lerpf(a[2], b[2], k), lerpf(a[3], b[3], k), lerpf(a[4], b[4], k)]
	return [40.0, -125.0, -60.0, 0.0]


func _pose_digger(t: float) -> void:
	var p := dig_pose(t) if working and is_instance_valid(driver) else [W.REST[0], W.REST[1], W.REST[2], 0.0]
	(dig["BG_Oberwagen"] as Node3D).rotation.y = deg_to_rad(float(p[3]) * kerb)
	(dig["BG_Ausleger"] as Node3D).rotation.x = deg_to_rad(p[0])
	(dig["BG_Stiel"] as Node3D).rotation.x = deg_to_rad(p[1])
	(dig["BG_Loeffel"] as Node3D).rotation.x = deg_to_rad(p[2])
	var cyl: Node3D = dig["BG_Zylinder"]
	var rod: Node3D = dig["BG_Kolben"]
	var side := (dig["BG_Oberwagen"] as Node3D).global_basis.x
	var way := rod.global_position - cyl.global_position
	if way.length() > 0.05:
		cyl.look_at(cyl.global_position + way, way.cross(side))
		rod.look_at(rod.global_position + way, way.cross(side))


# ------------------------------------------------------------------------------------------------------ Leute

func start_work() -> void:
	if working or not sys.staff.has_ready("bau", 2):
		return
	working = true
	aborted = ""
	var up_ := dig["BG_Oberwagen"] as Node3D
	driver = sys.staff.staff("bau", up_.global_transform * Vector3(0, 0, 0.1))
	driver.set_meta("keep_live", true)
	seat = {"front": Vector3.FORWARD, "pos": Vector3.ZERO, "face": 0.0}
	_seat()
	driver.seat = seat
	driver._begin_sit()
	driver.act_time = 1.0e9
	driver.sit_stage = 1
	var p := at(W.SHOVEL_AT)
	p.y = ground(p)
	var a := hire("bau", p, 0.0)
	shovel = Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = works.shovel_mesh()
	shovel.add_child(mi)
	root.add_child(shovel)
	spots["dig"] = func() -> Dictionary:
		var h := at(W.HEAP) - at(W.SHOVEL_AT)
		return {"at": p, "yaw": atan2(h.x, h.z)}
	grips["low"] = func(_a: RescueActor) -> Dictionary: return {"at": shovel.global_transform * Vector3(0, 0.62, 0), "style": "handle"}
	grips["high"] = func(_a: RescueActor) -> Dictionary: return {"at": shovel.global_transform * Vector3(0, 1.22, 0), "style": "handle"}
	shovel_t = 0.0
	a.begin(_shift())


func _shift() -> Array:
	return [{"do": "go", "at": "dig"}, {"do": "act", "time": 40.0, "hands": {"L": "low", "R": "high"}}, {"do": "act", "time": 5.0, "hands": {"R": "high"}}]


func _seat() -> void:
	var up_ := (dig["BG_Oberwagen"] as Node3D).global_transform
	var f := -up_.basis.z
	seat["pos"] = up_ * Kit.point("bagger", "sitz", Vector3(0, 0.72, 0.04)) + Vector3(0, 0.04, 0)
	seat["front"] = Vector3(f.x, 0, f.z).normalized()
	seat["face"] = atan2(f.x, f.z)
	if is_instance_valid(driver) and driver.state == Pedestrian.State.SIT:
		var sc: float = driver.model.scale.x
		driver.sit_to = (seat["pos"] as Vector3) + (seat["front"] as Vector3) * Balance.SIT_HIPS_BACK * sc
		driver.sit_to.y = (seat["pos"] as Vector3).y - (Balance.SIT_HIPS_UP - Balance.SIT_JOINT_ABOVE_SEAT) * sc
		driver.act_time = 1.0e9


func stop_work() -> void:
	if not working:
		return
	working = false
	if is_instance_valid(driver):
		driver.remove_meta("keep_live")
		if driver.state == Pedestrian.State.SIT:
			driver.act_time = 0.0
			var out := at(W.OUT)
			out.y = ground(out)
			driver.sit_out = out
		works.service_leave(driver)
	driver = null
	for a in crew:
		var ped := a.ped
		dismiss(a)
		if is_instance_valid(ped):
			works.service_leave(ped)
	crew.clear()
	if is_instance_valid(shovel):
		shovel.queue_free()
	if is_instance_valid(_hum):
		_hum.queue_free()


func _tick_shovel(delta: float) -> void:
	var a := crew[0]
	var f := Basis(Vector3.UP, a.ped.look_yaw)
	var busy: bool = a.step().get("do", "") == "act" and a.step().has("hands")
	var push := busy and (a.step()["hands"] as Dictionary).has("L")
	if push:
		shovel_t += delta
	var u := fposmod(shovel_t, W.SHOVEL_TIME) / W.SHOVEL_TIME
	var into := smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.35, 0.5, u))        # einstechen
	var lift := smoothstep(0.35, 0.55, u) * (1.0 - smoothstep(0.72, 0.95, u))       # heben und zur Seite werfen
	var turn := smoothstep(0.5, 0.68, u) * (1.0 - smoothstep(0.75, 0.98, u))
	var foot := a.ped.global_position
	var p := foot + f * Vector3(-0.12, 0.10 + 0.32 * lift, 0.62 + 0.22 * into)
	var lean := lerpf(0.55, 1.05, maxf(into, lift)) if push else 0.12
	var b := f * Basis(Vector3.UP, turn * 0.7) * Basis(Vector3.RIGHT, -lean)
	shovel.global_transform = Transform3D(b, p) if push else Transform3D(f * Basis(Vector3.RIGHT, -0.1), foot + f * Vector3(-0.28, 0.0, 0.3))
	if push and u > 0.24 and u - delta / W.SHOVEL_TIME <= 0.24:
		sys.play("schaufel", p, -9.0, 26.0)


func tick(delta: float, hour: float, workday: bool) -> void:
	time += delta
	if not up:
		return
	if not _todo.is_empty():
		_some(2)
		return
	if not near(W.DROP):
		if working:
			stop_work()
		return
	var dark: bool = works.night() > 0.08
	for l: Dictionary in lamps:
		if not is_instance_valid(l["glow"]):
			continue
		var on := dark and fposmod(time * 0.9 + float(l["phase"]), 1.0) < 0.3
		(l["glow"] as Node3D).visible = on
		if l["light"] != null:
			(l["light"] as OmniLight3D).light_energy = 1.4 if on else 0.0
	var should := workday and hour >= W.HOURS.x and hour < W.HOURS.y and not (hour >= W.LUNCH.x and hour < W.LUNCH.y) and time - _fled > W.FLED and near(W.PEOPLE)
	if should and not working:
		start_work()
	elif working and not should:
		stop_work()
	if not working:
		return
	dig_t += delta
	_pose_digger(dig_t)
	_seat()
	if _hum == null or not is_instance_valid(_hum):
		_hum = sys.loop("bagger", dig["BG_Oberwagen"], -7.0, 60.0)
	if not is_instance_valid(driver) or driver.state != Pedestrian.State.SIT or crew.is_empty() or not crew[0].ok():
		_fled = time                                       # Schreck, Schuss, Unfall: Für eine Weile arbeitet hier niemand
		stop_work()
		return
	if crew[0].idle():
		crew[0].begin(_shift())
	_tick_shovel(delta)
	_said -= delta
	var me := root.global_transform.affine_inverse() * sys.player_pos()
	if _said <= 0.0 and absf(me.x) < 0.9 and absf(me.z) < W.HALF - 1.0 and absf(me.y) < 1.5:
		_said = 14.0
		works.shout(crew[0].ped)
