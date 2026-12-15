extends SceneTree
## Prüfskript Fallen und Aufstehen: 40 Treffer aus verschiedenen Richtungen, gemessen wird (alles ohne Fenster):
## Zeit bis zur Ruhe (< 3 s), Endlage (Hüfte und Kopf < 0.35 m, nichts im Boden, gestreckt, nichts gekreuzt),
## Geschwindigkeit (< 8 m/s), Knie und Ellbogen überstrecken nie, Aufstehen endet stehend an der Stelle ohne Sprung.
## godot --headless --path godot --script tools/check_falls.gd [-- --n=40]

const REST_MAX := 3.0
const SPEED_MAX := 8.0
const HYPER_MAX := 15.0       # Grad Überstreckung, die geduldet werden

var failures := 0


func _initialize() -> void:
	var n := 40
	var verbose := false
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--n="):
			n = int(String(a).substr(4))
		elif String(a) == "--v":
			verbose = true
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = 1
	var fs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	fs.shape = box
	fs.position.y = -0.5
	floor_b.add_child(fs)
	root.add_child(floor_b)
	var region := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-200, 0, -200), Vector3(200, 0, -200), Vector3(200, 0, 200), Vector3(-200, 0, 200)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_mesh = nm
	root.add_child(region)
	var pl := Node3D.new()
	pl.add_to_group("player")
	root.add_child(pl)
	await process_frame
	for i in 6:
		await physics_frame
	var PedC = load("res://scripts/pedestrian.gd")
	var peds: Array = []
	var rest_t: Array = []
	var maxspeed: Array = []
	var hyper: Array = []
	var last_m: Array = []
	var hit_at: Array = []
	var lying_hips: Array = []
	for i in n:
		var p = PedC.new()
		root.add_child(p)
		p.setup(500 + i * 7, {}, "civil")
		p.global_position = Vector3((i % 8) * 4.0 - 14.0, 0.02, (i / 8) * 4.0 - 8.0)
		p.can_get_up_always = true
		peds.append(p)
		rest_t.append(-1.0)
		maxspeed.append(0.0)
		hyper.append(0.0)
		last_m.append({})
		hit_at.append(-1.0)
		lying_hips.append(Vector3.ZERO)
	for i in 30:
		await physics_frame
	# die Hälfte geht, die Hälfte steht
	for i in n:
		if i % 2 == 0:
			peds[i].go_to(peds[i].global_position + Vector3(0, 0, 40).rotated(Vector3.UP, i * 0.9), PedC.WALK_SPEED)
	for i in 45:
		await physics_frame
	var t := 0.0
	for i in n:
		var ang := TAU * float(i) / float(n) * 5.0 + 0.3     # Richtungen rundum, auch schräg
		var dir := Vector3(sin(ang), 0.0, cos(ang))
		peds[i].take_hit(dir, 999.0, peds[i].global_position - dir * 1.5)
		hit_at[i] = 0.0
	var phase_done: Array = []
	phase_done.resize(n)
	var getup_started: Array = []
	getup_started.resize(n)
	var getup_jump: Array = []
	getup_jump.resize(n)
	var prev_hips: Array = []
	prev_hips.resize(n)
	var end_info: Array = []
	end_info.resize(n)
	for i in n:
		phase_done[i] = false
		getup_started[i] = false
		getup_jump[i] = 0.0
		prev_hips[i] = Vector3.ZERO
		end_info[i] = {}
	var frames := 0
	while frames < 60 * 16:
		await physics_frame
		frames += 1
		t += 1.0 / 60.0
		for i in n:
			var p = peds[i]
			if p.state == PedC.State.RAGDOLL or p.state == PedC.State.STAGGER:
				if p.state == PedC.State.RAGDOLL:
					var sp := Ragdoll.max_speed(p.ragdoll)
					maxspeed[i] = maxf(maxspeed[i], sp)
					last_m[i] = LyingCheck.measure(p.ragdoll, p.skeleton, p.global_position.y)
					lying_hips[i] = p._hips_world()
					for b in ["DEF-shin.L", "DEF-shin.R", "DEF-forearm.L", "DEF-forearm.R"]:
						hyper[i] = maxf(hyper[i], -Ragdoll.flexion(p.ragdoll, p.skeleton, b))
			elif p.state == PedC.State.GETUP:
				if not getup_started[i]:
					getup_started[i] = true
					rest_t[i] = t - 0.0
				var h: Vector3 = p.skeleton.global_transform * p.skeleton.get_bone_global_pose(p.hips_bone).origin
				if prev_hips[i] != Vector3.ZERO:
					getup_jump[i] = maxf(getup_jump[i], h.distance_to(prev_hips[i]))
				prev_hips[i] = h
			elif getup_started[i] and not phase_done[i]:
				phase_done[i] = true
				var h: Vector3 = p.skeleton.global_transform * p.skeleton.get_bone_global_pose(p.hips_bone).origin
				var hd: Vector3 = p.skeleton.global_transform * p.skeleton.get_bone_global_pose(p.skeleton.find_bone("DEF-head")).origin
				end_info[i] = {"hips_y": h.y, "head_y": hd.y, "dist": Vector2(h.x - lying_hips[i].x, h.z - lying_hips[i].z).length()}
		var all_done := true
		for i in n:
			if not phase_done[i]:
				all_done = false
		if all_done:
			break
	var clean := 0
	var rest_ok := 0
	var speed_ok := 0
	var hyper_ok := 0
	var getup_ok := 0
	for i in n:
		var m: Dictionary = last_m[i]
		var probs: Array = LyingCheck.problems(m) if not m.is_empty() else ["keine Messung"]
		var rt: float = rest_t[i] - 0.0
		var rt_ok: bool = rt > 0.0 and rt - 0.0 < REST_MAX + 0.7   # + Taumeln und Wartezeit (0.5 s Ruhe)
		if probs.is_empty():
			clean += 1
		if rt_ok:
			rest_ok += 1
		if maxspeed[i] < SPEED_MAX:
			speed_ok += 1
		if hyper[i] < HYPER_MAX:
			hyper_ok += 1
		var e: Dictionary = end_info[i]
		var g_ok: bool = not e.is_empty() and e["hips_y"] > 0.7 and e["head_y"] > 1.25 and e["dist"] < 0.8 and getup_jump[i] < 0.35
		if g_ok:
			getup_ok += 1
		if verbose or not probs.is_empty() or not g_ok or maxspeed[i] >= SPEED_MAX or hyper[i] >= HYPER_MAX or not rt_ok:
			print("Fall %2d: Ruhe nach %.2f s, max %.1f m/s, überstreckt %.0f°, Hüfte %.2f Kopf %.2f gestreckt %.2f unten %.2f %s | aufgestanden %s (Sprung %.2f) %s" % [i, rt, maxspeed[i], hyper[i], m.get("hips_h", -1), m.get("head_h", -1), m.get("stretch", -1), m.get("lowest", -1), probs, g_ok, getup_jump[i], e])
	print("--- %d Fälle: sauber liegend %d, Ruhe rechtzeitig %d, Geschwindigkeit ok %d, Gelenke ok %d, Aufstehen ok %d" % [n, clean, rest_ok, speed_ok, hyper_ok, getup_ok])
	quit()
