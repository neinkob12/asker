class_name LeafPiles
extends Node3D
## Zusammengekehrte Laubhaufen unter Bäumen (Auftrag 69). Wer hindurchläuft, wirbelt Blätter auf und der Haufen wird flacher; ein Auto, eine
## Bahn oder eine Explosion reißt ihn auseinander. Die losen Blätter gehören danach `Papers` und fliegen mit Wind und Fahrtsog weiter.
## Ein MultiMesh, feste Plätze je Tag.

const B := preload("res://scripts/loses/loses_balance.gd")
const LEAVES := 260

var spots: Array = []                    # {pos (ohne Höhe), yaw, size}
var left := {}                           # Nummer → was noch da ist (0..1), fehlt = 1
var shown: Array = []                    # Nummern im Bild
var stirred := 0
var mm: MultiMesh
var _sys: Node
var _day := -1
var _t := 0.0
var _heights := {}                       # Nummer → Bodenhöhe (NAN = kein Platz)
var _step := {}


func setup(sys: Node) -> void:
	_sys = sys
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh()
	mm.instance_count = B.PILE_MAX
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = "Laubhaufen"
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-3000, -60, -3000), Vector3(6000, 200, 6000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	get_node("/root/Events").call("on", "vehicle_exploded", _on_blast)
	get_node("/root/Events").call("on", "street_swept", _on_swept)


func _exit_tree() -> void:
	get_node("/root/Events").call("off", "vehicle_exploded", _on_blast)
	get_node("/root/Events").call("off", "street_swept", _on_swept)


## Ein Haufen aus einzelnen Blättern: innen eine dunkle Kuppel, darüber Blätter, die dachziegelartig nach außen liegen.
static func _mesh() -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in LEAVES:
		var a := i * 2.39996
		var q := sqrt((i + 0.5) / LEAVES)                       # 0 Mitte … 1 Rand
		var h := 0.24 * (1.0 - q * q) * r.randf_range(0.8, 1.15) + 0.012
		var p := Vector3(cos(a) * q * B.PILE_R * r.randf_range(0.9, 1.08), h, sin(a) * q * B.PILE_R * r.randf_range(0.9, 1.08))
		var n := Vector3(p.x * 0.9, 0.55, p.z * 0.9) + Vector3(r.randf_range(-0.3, 0.3), 0, r.randf_range(-0.3, 0.3))
		var b := Basis(Quaternion(Vector3.UP, n.normalized())) * Basis(Vector3.UP, r.randf() * TAU)
		var size := r.randf_range(0.13, 0.2)
		var cell := 16 + r.randi() % 6
		var shade := lerpf(0.72, 1.0, h / 0.26) * r.randf_range(0.8, 1.05)
		var quad: Array = []
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			quad.append([p + b * Vector3(c.x * size, absf(c.x) * size * 0.22, c.y * size), Vector2((cell % 8 + 0.5 + c.x * 0.94) / 8.0, (floorf(cell / 8.0) + 0.5 + c.y * 0.94) / 4.0)])
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(shade, shade, shade))
			st.set_normal(n.normalized())
			st.set_uv(quad[k][1])
			st.add_vertex(quad[k][0])
	var mesh := st.commit()
	var leaf := StandardMaterial3D.new()
	leaf.albedo_texture = load("res://assets/loses/papier.png")
	leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf.alpha_scissor_threshold = 0.5
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.albedo_color = Color(0.86, 0.8, 0.76)
	leaf.vertex_color_use_as_albedo = true
	leaf.roughness = 0.85
	mesh.surface_set_material(0, leaf)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var a0 := i * TAU / 14.0
		var a1 := (i + 1) * TAU / 14.0
		for k: Array in [[0.0, a0, 0.15], [0.86, a0, 0.004], [0.86, a1, 0.004]]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(k[1]) * k[0] * B.PILE_R, k[2], sin(k[1]) * k[0] * B.PILE_R))
	st.commit(mesh)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.13, 0.085, 0.045)
	dark.roughness = 1.0
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(1, dark)
	return mesh


func _plan() -> void:
	_day = int(get_node("/root/GameState").get("day"))
	spots.clear()
	left.clear()
	_heights.clear()
	shown.clear()
	var world: Variant = _sys.get("game").get("world")
	if world == null:
		return
	var r := RandomNumberGenerator.new()
	var trees: Array = (world.get("placement") as Dictionary).get("trees", [])
	for i in trees.size():
		r.seed = hash([i, _day, 6931])
		if r.randf() > B.PILE_SHARE:
			continue
		var a := r.randf() * TAU
		var d := r.randf_range(1.15, 1.7)
		spots.append({"pos": Vector3(float(trees[i]["x"]) + cos(a) * d, 0.0, -float(trees[i]["y"]) + sin(a) * d), "yaw": r.randf() * TAU, "size": r.randf_range(0.7, 1.15)})


func amount(i: int) -> float:
	return float(left.get(i, 1.0))


func step(delta: float) -> void:
	_t += delta
	if _day != int(get_node("/root/GameState").get("day")):
		_plan()
	var me := _sys.call("player_pos") as Vector3
	if _t > 0.6:
		_t = 0.0
		_choose(me)
	if shown.is_empty():
		return
	var game: Node = _sys.get("game")
	var player: Node3D = game.get("player")
	if game.get("current_vehicle") == null and player != null and player.get("velocity") is Vector3:
		_tread(me, player.get("velocity"), 0.36, B.PILE_STEP, 0.16)
	if Engine.get_physics_frames() % 4 == 0:
		for group: String in ["vehicles", "traffic_vehicles", "trams"]:
			for n in get_tree().get_nodes_in_group(group):
				var v := n as Node3D
				if v == null or absf(v.global_position.x - me.x) > B.PILE_RANGE or absf(v.global_position.z - me.z) > B.PILE_RANGE:
					continue
				var vel := Vector3.ZERO
				if v.get("linear_velocity") is Vector3:
					vel = v.get("linear_velocity")
				elif v.get("veh") != null and v.get("speed") != null:
					vel = -v.global_transform.basis.z * float(v.get("speed"))
				if vel.length() > 1.5:
					_tread(v.global_position, vel, 1.9, B.PILE_CAR, 0.12)
	if Engine.get_physics_frames() % 6 == 0:
		for n in get_tree().get_nodes_in_group("pedestrians"):
			var p := n as CharacterBody3D
			if p != null and p.velocity.length() > 0.8 and absf(p.global_position.x - me.x) < 30.0 and absf(p.global_position.z - me.z) < 30.0:
				_tread(p.global_position, p.velocity, 0.3, B.PILE_STEP * 0.6, 0.35)


## Die nächsten Haufen ins Bild, ihre Bodenhöhe misst ein Strahl (einmal je Tag).
func _choose(me: Vector3) -> void:
	var near: Array = []
	for i in spots.size():
		var p: Vector3 = spots[i]["pos"]
		var d := Vector2(p.x - me.x, p.z - me.z).length_squared()
		if d < B.PILE_RANGE * B.PILE_RANGE and amount(i) > 0.05 and not is_nan(float(_heights.get(i, 0.0))):
			near.append([d, i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	shown.clear()
	var rays := 0
	for e: Array in near.slice(0, B.PILE_MAX):
		var i: int = e[1]
		if not _heights.has(i):
			if rays >= 3:
				continue
			rays += 1
			var p: Vector3 = spots[i]["pos"]
			var space := get_world_3d().direct_space_state
			var hits: Array = []
			for off: Vector3 in [Vector3.ZERO, Vector3(0.6, 0, 0), Vector3(-0.5, 0, 0.4)]:
				var q := PhysicsRayQueryParameters3D.create(p + off + Vector3(0, 2.6, 0), p + off + Vector3(0, -3.0, 0), 1 | 4 | 128)
				var hit := space.intersect_ray(q)
				hits.append((hit["position"] as Vector3).y if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.95 else 99.0)
			_heights[i] = hits[0] if absf(hits[0]) < 5.0 and absf(hits[0] - hits[1]) < 0.05 and absf(hits[0] - hits[2]) < 0.05 else NAN
			if is_nan(_heights[i]):
				continue
		shown.append(i)
	_write()


func _write() -> void:
	mm.visible_instance_count = shown.size()
	for k in shown.size():
		var i: int = shown[k]
		var s: Dictionary = spots[i]
		var a := amount(i)
		var wide := float(s["size"]) * lerpf(1.25, 1.0, a) * minf(a * 4.0, 1.0)      # zertreten wird er erst flach und breit
		var p: Vector3 = s["pos"]
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, s["yaw"]).scaled(Vector3(wide, maxf(a, 0.12) * float(s["size"]), wide)), Vector3(p.x, float(_heights[i]), p.z)))


func _tread(at: Vector3, vel: Vector3, r: float, take: float, every: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	for i: int in shown:
		var p: Vector3 = spots[i]["pos"]
		var reach := r + B.PILE_R * float(spots[i]["size"]) * 0.8
		if absf(p.x - at.x) > reach or absf(p.z - at.z) > reach or absf(float(_heights[i]) - at.y) > 1.2:
			continue
		if Vector2(p.x - at.x, p.z - at.z).length() > reach or vel.length() < 0.8 or now - float(_step.get(i, -9.0)) < every:
			continue
		_step[i] = now
		stir(i, vel, take, at)
		return


## Blätter lösen sich aus Haufen `i`.
func stir(i: int, vel: Vector3, take: float, from := Vector3.INF) -> void:
	var a := amount(i)
	if a <= 0.05:
		return
	stirred += 1
	left[i] = maxf(a - take, 0.0)
	var base := Vector3((spots[i]["pos"] as Vector3).x, float(_heights[i]) + 0.16 * a, (spots[i]["pos"] as Vector3).z)
	if from != Vector3.INF and take < 0.3:
		base = base.lerp(Vector3(from.x, base.y, from.z), 0.6)
	var speed := vel.length()
	_sys.call("scatter", "laub", base, vel * 0.42 + Vector3(0, 0.8 + minf(speed * 0.22, 3.0), 0), clampi(roundi(take * 34.0), 2, 12), 0.7 + minf(speed * 0.18, 2.4))
	(_sys.get("audio") as LosesAudio).play_at("leaf", base, clampf(-3.0 + speed, -2.0, 5.0))
	_write()


func _on_blast(d: Dictionary) -> void:
	if not (d.get("pos") is Vector3):
		return
	for i: int in shown.duplicate():
		var p: Vector3 = spots[i]["pos"]
		var to := Vector3(p.x - d["pos"].x, 0, p.z - d["pos"].z)
		if to.length() < 9.0:
			stir(i, to.normalized() * 14.0, 0.95)


func _on_swept(d: Dictionary) -> void:
	if d.get("pos") is Vector3:
		for i: int in shown.duplicate():
			if Vector2((spots[i]["pos"] as Vector3).x - d["pos"].x, (spots[i]["pos"] as Vector3).z - d["pos"].z).length() < float(d.get("radius", 1.5)):
				left[i] = 0.0
		_write()


func clear() -> void:
	_day = -1
	shown.clear()
	mm.visible_instance_count = 0


## Platz des nächsten Haufens (Testmenü, Prüfung).
func nearest_pile(me: Vector3) -> int:
	var best := -1
	var bd := INF
	for i: int in (shown if not shown.is_empty() else range(spots.size())):
		var d := (spots[i]["pos"] as Vector3).distance_squared_to(Vector3(me.x, 0, me.z))
		if d < bd and amount(i) > 0.5:
			bd = d
			best = i
	return best


func cheats(_add: Callable, place: Callable) -> void:
	var i := nearest_pile(_sys.call("player_pos"))
	if i >= 0:
		place.call("Zum nächsten Laubhaufen", (spots[i]["pos"] as Vector3) + Vector3(2.5, float(_heights.get(i, 0.0)) + 0.3, 0))
