extends SceneTree
## Prüft die Übergänge und Füße der Figuren (Auftrag 59, „Körper“; `PedSteps`, `PedFeet`), ohne Bilder und ohne die Stadt:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_steps.gd [-- --tabelle]
## Leute gehen los, halten an, drehen sich um, laufen Ecken und fliehen. Gemessen an der fertigen Pose: Rutscht der Standfuß? Springt
## ein Körperteil? Kommt jeder an, stimmt das Tempo der Flucht mit den Spielregeln?

const PARTS := ["DEF-toe.L", "DEF-toe.R", "DEF-shin.L", "DEF-shin.R", "DEF-hips", "DEF-head", "DEF-hand.L", "DEF-hand.R"]
const SEEDS := [104, 300, 302, 305, 311, 318, 322, 330]

const STAND := 6                         # Pedestrian.State.STAND

var ok := 0
var bad := 0
var table := false


func _check(what: String, good: bool, extra := "") -> void:
	if good:
		ok += 1
		if table:
			print("  gut: %s %s" % [what, extra])
	else:
		bad += 1
		print("FEHLER: %s %s" % [what, extra])


func _initialize() -> void:
	table = "--tabelle" in OS.get_cmdline_user_args()
	await process_frame
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	root.add_child(body)
	var reg := NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-190, 0, -190), Vector3(-190, 0, 190), Vector3(190, 0, 190), Vector3(190, 0, -190)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	reg.navigation_mesh = nm
	root.add_child(reg)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.look_at_from_position(Vector3(0, 5, 3), Vector3.ZERO)      # nah genug, dass die Füße ganz festgehalten werden
	MocapStyle.force(true)
	for i in 5:
		await physics_frame
	await _walks()
	await _flight()
	await _standing()
	await _fallen()
	await _old_way()
	print("check_steps: %d gut, %d Fehler" % [ok, bad])
	quit(1 if bad > 0 else 0)


func _ped(seed_value: int, at: Vector3, yaw := 0.0) -> Node3D:
	var p: Node3D = (load("res://scripts/pedestrian.gd") as GDScript).new()      # erst hier: im Skriptmodus stehen die Autoloads später bereit
	p.setup(seed_value)
	p.position = at + Vector3(0, 0.02, 0)
	root.add_child(p)
	p.temper = "flee"
	p.curious = false
	p.look_yaw = yaw
	p.model.rotation.y = yaw - p.rotation.y
	_hold(p)
	return p


func _hold(p: Node3D) -> void:
	p.stand_still()
	p.begin_act("idle")
	p.act_time = 99.0
	p.stand_timer = 99.0


## Messfühler an der fertigen Pose einer Figur
func _probe(p: Node3D) -> Dictionary:
	var d := {"way": 0.0, "slip": 0.0, "jump": 0.0, "jump_at": "", "pos": p.global_position, "parts": {}, "last": {}, "vel": {}, "low": 9.0}
	for b in PARTS:
		var h := BoneAttachment3D.new()
		h.bone_name = b
		p.skeleton.add_child(h)
		d["parts"][b] = h
	return d


func _measure(p: Node3D, d: Dictionary) -> void:
	var step := p.global_position - (d["pos"] as Vector3)
	d["pos"] = p.global_position
	d["way"] = float(d["way"]) + Vector2(step.x, step.z).length()
	var least := INF                                                 # der ruhigere der beiden Füße, die am Boden sein können
	var ground := INF
	var frame := Transform3D(Basis(Vector3.UP, p.look_yaw), p.global_position).affine_inverse()
	for b in PARTS:
		var w: Vector3 = (d["parts"][b] as Node3D).global_position
		var last: Dictionary = d["last"]
		if last.has(b) and b.begins_with("DEF-toe"):
			ground = minf(ground, w.y)
			if w.y < 0.06:
				var m: Vector3 = w - (last[b] as Vector3)
				least = minf(least, Vector2(m.x, m.z).length())
			d["low"] = minf(float(d["low"]), w.y)
		last[b] = w
		# Sprung: das Tempo eines Körperteils (zur Figur) ändert sich schlagartig
		var rel: Vector3 = frame * w
		if last.has("r" + b):
			var v: Vector3 = (rel - (last["r" + b] as Vector3)) * 60.0
			if (d["vel"] as Dictionary).has(b):
				var j := (v - (d["vel"][b] as Vector3)).length()
				if j > float(d["jump"]):
					d["jump"] = j
					d["jump_at"] = "%s bei „%s“ %s %.2f s, %s" % [b, p.steps.clip, p.steps.kind, p.steps.t, p.act]
			d["vel"][b] = v
		last["r" + b] = rel
	if least < 0.1 and ground < 0.03:                                # Ballen am Boden (Ruhehöhe 1,5 cm); schneller als 6 m/s schwingt er, statt zu rutschen
		d["slip"] = float(d["slip"]) + least


## Losgehen, anhalten, umdrehen, um die Ecke: acht Leute gehen denselben Weg mit Halt an jeder Ecke
func _walks() -> void:
	var peds: Array[Node3D] = []
	var probes := []
	for i in SEEDS.size():
		var p := _ped(SEEDS[i], Vector3(i * 1.6 - 5.6, 0, -2.0))
		peds.append(p)
	for f in 20:
		await physics_frame
	for p in peds:
		probes.append(_probe(p))
	await physics_frame
	var stops := [Vector3(0, 0, 3.5), Vector3(0, 0, 0.2), Vector3(0, 0, 3.0)]
	for leg in 3:
		for p in peds:
			p.go_to(Vector3(p.position.x, 0, -2.0) + (stops[leg] as Vector3), 1.3)
		for f in 60 * 5:
			await physics_frame
			for i in peds.size():
				if peds[i].state == STAND and peds[i].act != "idle":
					_hold(peds[i])
				_measure(peds[i], probes[i])
		for i in peds.size():
			var d: float = peds[i]._flat_dist(peds[i].global_position, Vector3(peds[i].order_target.x, 0, peds[i].order_target.z))
			_check("Weg %d, Person %d kommt an" % [leg, SEEDS[i]], peds[i].state == STAND and d < 1.0, "%.2f m" % d)
	for i in peds.size():
		var d: Dictionary = probes[i]
		_report("gehen %d" % SEEDS[i], d, 5.0, 3.5)
		var c: Dictionary = peds[i].steps.counts
		var starts := 0
		var turns := 0
		for k in c:
			starts += int(c[k]) if String(k).begins_with("Start") else 0
			turns += int(c[k]) if String(k).begins_with("Turn") else 0
		_check("Person %d geht mit Aufnahme los und dreht sich mit Schritten um" % SEEDS[i], starts >= 3 and turns >= 2, str(c))
		peds[i].queue_free()
	await process_frame


func _report(what: String, d: Dictionary, slip: float, jump: float) -> void:
	var s := 100.0 * float(d["slip"]) / maxf(float(d["way"]), 0.01)
	_check("%s: Füße stehen fest (höchstens %.0f %%)" % [what, slip], s <= slip, "%.1f %% auf %.1f m" % [s, d["way"]])
	_check("%s: kein Körperteil springt" % what, float(d["jump"]) <= jump, "%.1f m/s in einem Schritt, %s" % [d["jump"], d["jump_at"]])
	_check("%s: kein Fuß unter dem Boden" % what, float(d["low"]) > -0.02, "%.3f m" % d["low"])


## Flucht aus dem Stand in vier Richtungen: so schnell und so weit wie ohne Aufnahmen
func _flight() -> void:
	var gone := {}
	var slid := {}
	for new_way in [false, true]:
		MocapStyle.force(new_way)
		var peds: Array[Node3D] = []
		var probes := []
		for i in 4:
			peds.append(_ped(400 + i, Vector3(i * 2.0 - 3.0, 0, 0), i * PI * 0.5))
		for f in 20:
			await physics_frame
		for p in peds:
			probes.append(_probe(p))
			p.panic(p.global_position + Vector3(0.3, 0, 6))
			p.motion.panic_want = 0.0
			p.motion.stumble_cd = 99.0
		for f in 100:
			await physics_frame
			for i in 4:
				_measure(peds[i], probes[i])
		for i in 4:
			var far := peds[i].global_position.distance_to(Vector3(i * 2.0 - 3.0, 0, 0))
			if new_way:
				_check("Flucht %d so weit wie bisher" % i, absf(far - float(gone[i])) < 0.35, "%.2f m statt %.2f m in 1,7 s" % [far, gone[i]])
				# Wer sich beim Losrennen erst umdreht (0), rutscht am meisten: Der Weg gehört den Spielregeln, nicht der Aufnahme
				_report("Flucht %d" % i, probes[i], 12.0 if i == 0 else 6.0, 6.5)
				var now := float(probes[i]["slip"])
				_check("Flucht %d rutscht höchstens halb so viel wie bisher" % i, now <= float(slid[i]) * 0.5, "%.2f m statt %.2f m" % [now, slid[i]])
			else:
				gone[i] = far
				slid[i] = probes[i]["slip"]
			peds[i].queue_free()
		await process_frame


## Im Stand drehen (kleine und große Winkel): Die Füße setzen nach, statt über den Boden zu schrauben
func _standing() -> void:
	var p := _ped(104, Vector3.ZERO)
	for f in 20:
		await physics_frame
	var d := _probe(p)
	for by in [0.5, -0.6, 1.4, -2.0, 3.0]:
		p.stand_yaw = p.look_yaw + by
		var goal: float = p.stand_yaw
		for f in 60 * 3:
			await physics_frame
			p.act_time = 99.0
			p.stand_timer = 99.0
			_measure(p, d)
		_check("dreht im Stand um %.1f rad" % by, absf(wrapf(p.look_yaw - goal, -PI, PI)) < 0.06, "Rest %.2f" % wrapf(p.look_yaw - goal, -PI, PI))
	_check("im Stand rutschen die Füße nicht", float(d["slip"]) < 0.35, "%.2f m in 15 s" % d["slip"])
	_check("im Stand springt nichts", float(d["jump"]) < 3.2, "%.1f m/s, %s" % [d["jump"], d["jump_at"]])
	# Schreck: sackt zusammen und kommt wieder hoch, die Füße bleiben stehen
	var before := float(d["slip"])
	var high: float = (d["parts"]["DEF-hips"] as Node3D).global_position.y
	var low := high
	p.figure_life.startle_now(Vector3(4, 0, 2))
	for f in 70:
		await physics_frame
		_measure(p, d)
		low = minf(low, (d["parts"]["DEF-hips"] as Node3D).global_position.y)
	_check("Schreck geht in die Knie", high - low > 0.06 and high - low < 0.25, "%.2f m" % (high - low))
	_check("beim Schreck bleiben die Füße stehen", float(d["slip"]) - before < 0.05, "%.3f m" % (float(d["slip"]) - before))
	_check("danach steht er wieder", absf((d["parts"]["DEF-hips"] as Node3D).global_position.y - high) < 0.03)
	p.queue_free()
	await process_frame


## `--anim=alt`: keine neue Schicht, kein Übergang im Baum
## Wer unter den dünnen Straßenboden gedrückt wird, fällt nicht endlos (gefunden mit `check_scenarios`: ein Sanitäter an der Wagentür).
func _fallen() -> void:
	var p := _ped(640, Vector3(6, -1.2, 6))
	await physics_frame
	for i in 90:
		await physics_frame
	_check("unter den Boden geraten: steht wieder oben", p.global_position.y > -0.1, "y %.2f" % p.global_position.y)
	p.queue_free()


func _old_way() -> void:
	MocapStyle.force(false)
	var p := _ped(104, Vector3.ZERO)
	_check("alt: ohne Übergänge", not p.steps.on and p.foot_lock == null and not p.anim_nodes.has("step0"))
	p.go_to(Vector3(0, 0, 4), 1.3)
	for f in 240:
		await physics_frame
	_check("alt: kommt an", p.state == STAND)
	p.queue_free()
	await process_frame
	MocapStyle.force(true)
