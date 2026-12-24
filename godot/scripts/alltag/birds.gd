class_name AlltagBirds
extends Node3D
## Spatzen und Möwen (docs/alltag.md): ein MultiMesh je Teil (Rumpf, zwei Flügel), keine Knoten je Vogel. Spatzen hüpfen dort, wo gekrümelt wird oder
## Bänke stehen; Möwen kreisen am Rhein und holen sich, was jemand in der Hand hat. Tauben gehören `life/ambient/pigeons.gd`.

const D := preload("res://scripts/alltag/animal_data.gd")
const DIR := "res://assets/alltag/tiere/"

var part: AlltagAnimals
var sys: AlltagSystem
var flocks := {}                         # Art -> {mm: [Rumpf, links, rechts], birds: [], home, spec}
var _river: PackedVector2Array
var _t := 0.0
var _next_flock := 3.0
var _guest := 0.0                        # s, die Möwen aus dem Testmenü auch weitab vom Rhein bleiben
var _next_theft := 12.0
var _cry := 4.0


func setup(p: AlltagAnimals) -> void:
	part = p
	sys = p.sys
	for kind: String in ["spatz", "moewe"]:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + kind + ".json"))
		var many := int(D.MAX["sparrows" if kind == "spatz" else "gulls"][1])
		var wing := _mesh(d["fluegel"], false)
		var fl := {"mm": [_mmi(_mesh(d["rumpf"], false), many, kind), _mmi(wing, many, kind), _mmi(_mesh(d["fluegel"], true), many, kind)], "birds": [], "home": Vector3.INF,
			"shoulder": Vector3(d["shoulder"][0], d["shoulder"][1], d["shoulder"][2])}
		flocks[kind] = fl
	var world: Variant = sys.game.get("world")
	if world != null and world.placement.has("water"):
		var w: Array = world.placement["water"][0]
		for i in range(0, w.size(), 2):
			_river.append(Vector2(float(w[i]), -float(w[i + 1])))


static func _mesh(l: Dictionary, mirror: bool) -> ArrayMesh:
	var p := Marshalls.base64_to_raw(l["pos"]).to_float32_array()
	var n := Marshalls.base64_to_raw(l["nor"]).to_float32_array()
	var c := Marshalls.base64_to_raw(l["col"]).to_float32_array()
	var t := Marshalls.base64_to_raw(l["tri"]).to_int32_array()
	var sx := -1.0 if mirror else 1.0
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	for i in int(l["n"]):
		V.append(Vector3(p[i * 3] * sx, p[i * 3 + 1], p[i * 3 + 2]))
		N.append(Vector3(n[i * 3] * sx, n[i * 3 + 1], n[i * 3 + 2]))
		C.append(Color(c[i * 3], c[i * 3 + 1], c[i * 3 + 2]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_INDEX] = t
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _mmi(mesh: Mesh, many: int, kind: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = many
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind == "moewe" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 200, 4000))
	add_child(mi)
	return mi


func tick(delta: float) -> void:
	var pp := sys.player_pos()
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		_plan(pp)
	_sparrows(delta, pp)
	_gulls(delta, pp)
	_draw()


func _plan(pp: Vector3) -> void:
	var lv := AlltagSystem.level()
	var h := sys.hour()
	var day := h > 6.0 and h < 20.5
	# Spatzen
	var fl: Dictionary = flocks["spatz"]
	_next_flock -= 0.5
	if not fl["birds"].is_empty() and ((fl["home"] as Vector3).distance_to(pp) > 38.0 or not day and not sys.in_view(fl["home"])):
		fl["birds"].clear()
	if fl["birds"].is_empty() and _next_flock < 0.0 and day and sys.rain() < 0.2 and int(D.MAX["sparrows"][lv]) > 0 and not sys.indoors():
		_next_flock = 4.0
		var at := _feast(pp)
		if at != Vector3.INF:
			sparrows_at(at, int(D.MAX["sparrows"][lv]))
	# Möwen
	var gl: Dictionary = flocks["moewe"]
	var bank := _bank(pp)
	_guest = maxf(_guest - 0.5, 0.0)
	if _guest > 0.0:
		pass
	elif bank == Vector3.INF or bank.distance_to(pp) > 95.0 or sys.indoors():
		gl["birds"].clear()
	elif gl["birds"].is_empty() and h > 5.5 and h < 21.5:
		gulls_at(bank, int(D.MAX["gulls"][lv]))
	elif not gl["birds"].is_empty():
		gl["home"] = (gl["home"] as Vector3).lerp(bank, 0.1)


## Wo es etwas zu picken gibt: Krümel, sonst eine Bank in der Nähe
func _feast(pp: Vector3) -> Vector3:
	var drops: AlltagDrops = sys.part("drops")
	if drops != null:
		for c: Variant in drops.crumbs:
			var p: Vector3 = c if c is Vector3 else c["pos"]
			var d := p.distance_to(pp)
			if d > 5.0 and d < 28.0:
				return p
	for i in 6:
		if Seats.list.is_empty():
			return Vector3.INF
		var s: Dictionary = Seats.list[sys.rng.randi() % Seats.list.size()]
		var p: Vector3 = s["pos"]
		var d := p.distance_to(pp)
		if d < 32.0 and d > 9.0:
			var at := p + (s["front"] as Vector3) * 1.3
			var y := sys.ground(Vector3(at.x, pp.y, at.z))
			if not is_nan(y):
				return Vector3(at.x, y, at.z)
	return Vector3.INF


func _bank(pp: Vector3) -> Vector3:
	if _river.is_empty():
		return Vector3.INF
	var best := Vector3.INF
	var bd := 1.0e9
	var p := Vector2(pp.x, pp.z)
	for i in _river.size():
		var a := _river[i]
		var b := _river[(i + 1) % _river.size()]
		if a.x > 655.0 and b.x > 655.0:
			continue
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < bd:
			bd = d
			best = Vector3(q.x, 0, q.y)
	return best


func sparrows_at(at: Vector3, many: int) -> void:
	var fl: Dictionary = flocks["spatz"]
	fl["home"] = at
	fl["birds"].clear()
	fl["alarm"] = 0.0
	for i in many:
		var a := sys.rng.randf() * TAU
		var p := at + Vector3(cos(a), 0, sin(a)) * sys.rng.randf_range(0.2, 1.5)
		fl["birds"].append({"pos": p, "from": p, "to": p, "hop": 1.0, "wait": sys.rng.randf() * 1.5, "yaw": a, "peck": 0.0, "mode": "boden", "vel": Vector3.ZERO, "flap": sys.rng.randf(), "t": 0.0, "open": 0.0, "pitch": 0.0, "roll": 0.0, "scale": sys.rng.randf_range(0.93, 1.07)})


func _sparrows(delta: float, pp: Vector3) -> void:
	var fl: Dictionary = flocks["spatz"]
	if fl["birds"].is_empty():
		return
	var home: Vector3 = fl["home"]
	var rush: float = (sys.game.player.velocity as Vector3).length() if sys.on_foot() else 12.0
	if home.distance_to(pp) < 2.3 + minf(rush, 6.0) * 0.45:
		scare(pp, 6.0)
	fl["alarm"] = maxf(float(fl.get("alarm", 0.0)) - delta, 0.0)
	if sys.rng.randf() < delta * 0.35 and home.distance_to(pp) < 22.0:
		sys.sound("tschilpen", home + Vector3(0, 0.2, 0), -9.0, sys.rng.randf_range(0.94, 1.1))
	for b: Dictionary in fl["birds"]:
		b["t"] = float(b["t"]) + delta
		b["open"] = move_toward(float(b["open"]), 0.0 if b["mode"] == "boden" else 1.0, delta * 9.0)
		b["flap"] = fmod(float(b["flap"]) + delta * 13.0, 1.0)
		if b["mode"] == "boden":
			b["peck"] = maxf(float(b["peck"]) - delta * 4.5, 0.0)
			b["pitch"] = sin(float(b["peck"]) * PI) * 0.95
			b["roll"] = 0.0
			if float(b["hop"]) < 1.0:                             # Hüpfer mit beiden Beinen
				b["hop"] = minf(float(b["hop"]) + delta / 0.13, 1.0)
				var k := float(b["hop"])
				b["pos"] = (b["from"] as Vector3).lerp(b["to"], k) + Vector3(0, sin(k * PI) * 0.035, 0)
			else:
				b["wait"] = float(b["wait"]) - delta
				if float(b["wait"]) < 0.0:
					b["wait"] = sys.rng.randf_range(0.08, 0.9)
					if sys.rng.randf() < 0.45:
						b["peck"] = 1.0
					else:
						var dir := float(b["yaw"]) + sys.rng.randf_range(-1.1, 1.1)
						var out: Vector3 = home - (b["pos"] as Vector3)
						if out.length() > 1.7:
							dir = atan2(out.x, out.z)
						b["yaw"] = dir
						b["from"] = b["pos"]
						b["to"] = (b["pos"] as Vector3) + Vector3(sin(dir), 0, cos(dir)) * sys.rng.randf_range(0.05, 0.13)
						b["hop"] = 0.0
		elif b["mode"] == "auf":
			var v: Vector3 = b["vel"]
			v.y = move_toward(v.y, 1.6, delta * 5.0)
			b["vel"] = v
			b["pos"] = (b["pos"] as Vector3) + v * delta
			b["yaw"] = atan2(v.x, v.z)
			b["pitch"] = -0.35
			if float(b["t"]) > 4.0 + float(b["scale"]) and float(fl["alarm"]) <= 0.0:
				b["mode"] = "ab"
				var a := sys.rng.randf() * TAU
				b["to"] = home + Vector3(cos(a), 0, sin(a)) * sys.rng.randf_range(0.2, 1.4)
		else:
			var to: Vector3 = (b["to"] as Vector3) - (b["pos"] as Vector3)
			var d := to.length()
			var v := (b["vel"] as Vector3).lerp(to.normalized() * clampf(d * 1.6, 0.8, 6.0), minf(delta * 4.0, 1.0))
			b["vel"] = v
			b["pos"] = (b["pos"] as Vector3) + v * delta
			b["yaw"] = atan2(v.x, v.z)
			b["pitch"] = 0.1 if d > 1.5 else -0.5
			if d < 0.12:
				b["pos"] = b["to"]
				b["from"] = b["to"]
				b["mode"] = "boden"
				b["hop"] = 1.0


func gulls_at(bank: Vector3, many: int) -> void:
	var fl: Dictionary = flocks["moewe"]
	fl["home"] = bank
	fl["birds"].clear()
	for i in many:
		var a := sys.rng.randf() * TAU
		fl["birds"].append({"pos": bank + Vector3(cos(a) * 20.0, 14.0, sin(a) * 20.0), "vel": Vector3(-sin(a), 0, cos(a)) * 7.0, "phase": a, "r": sys.rng.randf_range(9.0, 26.0), "high": sys.rng.randf_range(6.0, 15.0),
			"dir": 1.0 if i % 3 != 0 else -1.0, "yaw": 0.0, "pitch": 0.0, "roll": 0.0, "open": 1.0, "flap": sys.rng.randf(), "beat": 0.0, "mode": "kreist", "scale": sys.rng.randf_range(0.93, 1.05), "t": 0.0, "prey": 0})


func _gulls(delta: float, pp: Vector3) -> void:
	var fl: Dictionary = flocks["moewe"]
	if fl["birds"].is_empty():
		return
	var home: Vector3 = fl["home"]
	_cry -= delta
	if _cry < 0.0:
		_cry = sys.rng.randf_range(3.0, 9.0)
		var g: Dictionary = fl["birds"][sys.rng.randi() % fl["birds"].size()]
		if (g["pos"] as Vector3).distance_to(pp) < 70.0:
			sys.sound("moewe", g["pos"], 4.0, sys.rng.randf_range(0.92, 1.08))
	_next_theft -= delta
	if _next_theft < 0.0:
		_next_theft = 3.0
		if theft():
			_next_theft = sys.rng.randf_range(45.0, 90.0)
	for b: Dictionary in fl["birds"]:
		b["t"] = float(b["t"]) + delta
		var goal: Vector3
		var speed := 7.5
		if b["mode"] == "stuerzt":
			var v: Variant = instance_from_id(int(b["prey"]))
			if not sys.alive(v) or float(b["t"]) > 9.0:
				b["mode"] = "kreist"
				goal = home
			else:
				goal = (v as Node3D).global_position + Vector3(0, 1.35, 0)
				speed = 11.0
				if (b["pos"] as Vector3).distance_to(goal) < 0.75:
					_snatch(v, b)
		else:
			b["phase"] = float(b["phase"]) + delta * float(b["dir"]) * 6.5 / float(b["r"])
			goal = home + Vector3(cos(b["phase"]) * float(b["r"]) + 8.0, float(b["high"]) + sin(float(b["t"]) * 0.4) * 1.5, sin(b["phase"]) * float(b["r"]))
		var want := (goal - (b["pos"] as Vector3)).limit_length(speed)
		if want.length() < 6.0:
			want = want.normalized() * 6.0
		var vel := (b["vel"] as Vector3).lerp(want, 1.0 - exp(-delta * (3.2 if b["mode"] == "stuerzt" else 1.3)))
		var turn := wrapf(atan2(vel.x, vel.z) - float(b["yaw"]), -PI, PI)
		b["roll"] = lerpf(float(b["roll"]), clampf(-turn / maxf(delta, 0.001) * 0.5, -0.8, 0.8), minf(delta * 3.0, 1.0))
		b["yaw"] = atan2(vel.x, vel.z)
		b["pitch"] = clampf(-vel.y / 9.0, -0.6, 1.0)
		b["vel"] = vel
		b["pos"] = (b["pos"] as Vector3) + vel * delta
		# segelt meist, schlägt beim Steigen
		var beat := 1.0 if vel.y > 0.5 or fmod(float(b["t"]) + float(b["r"]), 9.0) < 2.2 else 0.0
		b["beat"] = lerpf(float(b["beat"]), beat, minf(delta * 3.0, 1.0))
		b["flap"] = fmod(float(b["flap"]) + delta * 2.6, 1.0)


## Eine Möwe holt sich das Brötchen: jemand mit Essen am Ufer
func theft() -> bool:
	var fl: Dictionary = flocks["moewe"]
	var carry: AlltagCarry = sys.part("carry")
	if carry == null or fl["birds"].is_empty():
		return false
	for e: Array in sys.near(sys.player_pos(), 28.0):
		var ped: Pedestrian = e[1]
		if (fl["home"] as Vector3).distance_to(ped.global_position) < 60.0 and sys.is_free(ped) and not carry.item_of(ped, ["eis", "brezel", "doener"]).is_empty():
			var g: Dictionary = fl["birds"][0]
			g["mode"] = "stuerzt"
			g["prey"] = ped.get_instance_id()
			g["t"] = 0.0
			sys.sound("moewe", g["pos"], 5.0)
			return true
	return false


func _snatch(ped: Pedestrian, b: Dictionary) -> void:
	b["mode"] = "kreist"
	b["vel"] = (b["vel"] as Vector3) * 0.7 + Vector3(0, 6.0, 0)
	var carry: AlltagCarry = sys.part("carry")
	var it := carry.item_of(ped, ["eis", "brezel", "doener"])
	if it.is_empty():
		return
	carry.remove(ped, it)
	sys.count("theft")
	sys.sound("flattern", ped.global_position + Vector3(0, 1.5, 0), 0.0)
	var drops: AlltagDrops = sys.part("drops")
	if drops != null:
		for i in 3:
			drops.crumb(ped.global_position + Vector3(sys.rng.randf_range(-0.4, 0.4), 0, sys.rng.randf_range(-0.4, 0.4)))
	var doings: AlltagDoings = sys.part("doings")
	if doings != null and sys.is_free(ped):
		doings.start(ped, "schimpfen", [], [ped.global_position, b["pos"]])
	sys.say(ped, ["Ey! Das war mein Essen!", "Das Mistvieh! Hast du das gesehen?", "Vier Euro fünfzig! Weg!"], 16.0, true)


func scare(pos: Vector3, reach: float) -> void:
	var fl: Dictionary = flocks.get("spatz", {})
	if fl.is_empty() or fl["birds"].is_empty() or (fl["home"] as Vector3).distance_to(pos) > reach:
		return
	var up := false
	for b: Dictionary in fl["birds"]:
		if b["mode"] != "auf":
			up = up or b["mode"] == "boden"
			b["mode"] = "auf"
			b["t"] = sys.rng.randf() * 0.4
			var dir: Vector3 = (b["pos"] as Vector3) - pos
			dir.y = 0.0
			b["vel"] = dir.normalized().rotated(Vector3.UP, sys.rng.randf_range(-0.6, 0.6)) * sys.rng.randf_range(3.2, 4.6) + Vector3(0, sys.rng.randf_range(2.6, 3.8), 0)
	if up:
		sys.count("scatter")
		sys.sound("flattern", fl["home"] + Vector3(0, 0.4, 0), -2.0)
	fl["alarm"] = 9.0


func _draw() -> void:
	for kind: String in flocks:
		var fl: Dictionary = flocks[kind]
		var list: Array = fl["birds"]
		var mm: Array = fl["mm"]
		if not list.is_empty() and sys.eye.distance_to(fl["home"]) > (30.0 if kind == "moewe" else 7.0) and not sys.seen(fl["home"]) and (mm[0] as MultiMeshInstance3D).multimesh.visible_instance_count == list.size():
			continue                                             # der Schwarm liegt hinter der Kamera
		for i in 3:
			(mm[i] as MultiMeshInstance3D).multimesh.visible_instance_count = list.size()
		var sh: Vector3 = fl["shoulder"]
		for i in list.size():
			var b: Dictionary = list[i]
			var bas := (Basis(Vector3.UP, b["yaw"]) * Basis(Vector3.RIGHT, b["pitch"]) * Basis(Vector3.BACK, b["roll"])).scaled_local(Vector3.ONE * float(b["scale"]))
			var xf := Transform3D(bas, b["pos"])
			(mm[0] as MultiMeshInstance3D).multimesh.set_instance_transform(i, xf)
			var open := float(b["open"])
			var amt := 0.95 if kind == "spatz" else lerpf(0.06, 0.62, float(b["beat"]))
			var a := sin(float(b["flap"]) * TAU) * amt * open + (0.10 if kind == "moewe" else 0.0)
			for s in 2:
				var sx := 1.0 if s == 0 else -1.0
				# angelegt: Flügel nach hinten geklappt, flach am Rumpf
				var w := Basis(Vector3.BACK, sx * a) * Basis(Vector3.UP, sx * lerpf(1.42, 0.0, open)) * Basis(Vector3.RIGHT, 0.0) if open > 0.02 else Basis(Vector3.UP, sx * 1.42) * Basis(Vector3.RIGHT, -sx * 0.0)
				if open < 0.98:
					w = w * Basis(Vector3.RIGHT, (1.0 - open) * 0.9)
				var o := Vector3(sh.x * sx, sh.y, sh.z)
				(mm[1 + s] as MultiMeshInstance3D).multimesh.set_instance_transform(i, xf * Transform3D(w.scaled_local(Vector3.ONE * lerpf(0.72, 1.0, open)), o))


func clear() -> void:
	for k: String in flocks:
		flocks[k]["birds"].clear()


func cheats(add: Callable) -> void:
	add.call("Alltag: Tiere", "Spatzen vor dir", func() -> String:
		var f := -get_viewport().get_camera_3d().global_basis.z
		sparrows_at(sys.player_pos() + Vector3(f.x, 0, f.z).normalized() * 5.0, 10)
		return "Lauf hinein, dann fliegen sie auf.")
	add.call("Alltag: Tiere", "Möwen hier, eine klaut Essen", func() -> String:
		gulls_at(sys.player_pos(), 5)
		_guest = 60.0
		var carry: AlltagCarry = sys.part("carry")
		for e: Array in sys.near(sys.player_pos(), 20.0):
			if carry != null and sys.is_free(e[1]):
				if carry.item_of(e[1], ["eis", "brezel", "doener"]).is_empty():
					carry.strip(e[1])
					carry.has[(e[1] as Object).get_instance_id()] = {"ped": e[1], "items": [], "state": (e[1] as Pedestrian).state}
					carry.give(e[1], "doener")
				break
		return "Achte auf den Himmel." if theft() else "Niemand hat etwas zu essen.")
