extends SceneTree
## Prüfskript „Kampfgefühl der Hände“ (Auftrag 56, Strang haende), ohne Bild und ohne Stadt:
##   godot --headless --path godot --script tools/check_melee_feel.gd        (`-- --nur-messen` druckt nur die Tabelle der Größen)
## Prüft: Größe der Faust im Bild je Haltung, Ruhe fast aus dem Bild, jeder Schlag endet am Fadenkreuz, Treffer und Trefferbild sind
## dasselbe Bild (auch bei Schläger und Messer, gegen `WeaponDefs`), die Schläge haben erkennbar verschiedene Bahnen, Phasen (Ausholen,
## Vorschnellen, Halt, Zurückfedern), Fehlschlag geht durch, nichts springt zwischen zwei Bildern (alle Übergänge), nichts kommt der
## Kamera zu nah, die Kamera bewegt sich dosiert und kommt zur Ruhe. Endet immer mit quit().
## Gemessen wird am Skelett der Hände, so wie es im Bild steht. Autoloads gibt es hier nicht (kein `Player`).

const DT := 1.0 / 60.0
const FOV := 78.0
var checks := 0
var errors := 0
var cam: Camera3D
var hands: Hands
var contacts: Array = []            # {kind, side, power, t}
var swing_hits: Array = []
var clock := 0.0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		errors += 1
		print("  FEHLER ", what)


func _initialize() -> void:
	cam = Camera3D.new()
	cam.fov = FOV
	root.add_child(cam)
	hands = Hands.new()
	cam.add_child(hands)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_step(120)
	_sizes()
	if not ("--nur-messen" in OS.get_cmdline_user_args()):
		hands.strike_contact.connect(func(k: String, s: int, p: float) -> void: contacts.append({"kind": k, "side": s, "power": p, "t": clock}))
		hands.swing_hit.connect(func(k: String) -> void: swing_hits.append({"kind": k, "t": clock}))
		_strikes()
		_paths()
		_miss_and_stop()
		_weapons()
		_jumps()
		_camera()
		_chain()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)


func _step(n: int, move := 0.0, block := false) -> void:
	for i in n:
		clock += DT
		hands.update_motion(DT, move, clock * move * 1.55, block)


func _calm() -> void:
	hands.punch_t = -1.0
	hands.guard_time = 0.0
	hands.set_charge(0.0)
	hands.set_weapon("")
	_step(150)


# --- Messen am Skelett ---

## Punkte der Hand `i` im Raum der Kamera mit Radius: Handgelenk, Knöchel, alle Glieder der vier Finger.
func _points(i: int) -> Array:
	var sk := hands.skeletons[i] as Skeleton3D
	var to_cam := cam.global_transform.affine_inverse() * sk.global_transform
	var sc := absf(to_cam.basis.get_scale().y)
	var out := [[to_cam * sk.get_bone_global_pose(0).origin, 0.028 * sc]]
	for f in 4:
		for j in 3:
			var g := sk.get_bone_global_pose(HandMesh.bone_of_finger(f, j))
			var r := float(HandMesh.FINGER_R[f]) * sc
			out.append([to_cam * g.origin, r])
			out.append([to_cam * (g * Vector3(0, 0, -float(HandMesh.FINGER_LEN[f][j]))), r])
	return out


## Umriss der Hand im Bild in Anteilen der halben Bildhöhe: Rect2 (x rechts, y hoch), Mitte = Fadenkreuz.
func _outline(i: int, only_fist := false) -> Rect2:
	var half := tan(deg_to_rad(FOV * 0.5))
	var lo := Vector2(9, 9)
	var hi := Vector2(-9, -9)
	for p in _points(i).slice(1 if only_fist else 0):
		var v: Vector3 = p[0]
		var d := maxf(-v.z, 0.01) * half
		var c := Vector2(v.x, v.y) / d
		var r := float(p[1]) / d
		lo = lo.min(c - Vector2(r, r))
		hi = hi.max(c + Vector2(r, r))
	return Rect2(lo, hi - lo)


## Höhe der geballten Faust ohne Handgelenk (Knöchel und Finger) in Prozent der Bildhöhe.
func _fist(i: int) -> float:
	return _outline(i, true).size.y * 50.0


## Höhe der ganzen Hand (Handgelenk bis Knöchel) in Prozent der Bildhöhe.
func _height(i: int) -> float:
	return _outline(i).size.y * 50.0


## Vom Umriss sichtbarer Teil der Hand in Prozent der Bildhöhe (Bildrand unten bei −1).
func _visible(i: int) -> float:
	var r := _outline(i)
	return maxf(r.end.y - maxf(r.position.y, -1.0), 0.0) * 50.0


## Mitte der vorderen Knöchel (Zeige- und Mittelfinger) im Raum der Kamera.
func _knuckles(i: int) -> Vector3:
	var sk := hands.skeletons[i] as Skeleton3D
	var to_cam := cam.global_transform.affine_inverse() * sk.global_transform
	return to_cam * ((sk.get_bone_global_pose(HandMesh.bone_of_finger(0, 0)).origin + sk.get_bone_global_pose(HandMesh.bone_of_finger(1, 0)).origin) * 0.5)


func _screen(v: Vector3) -> Vector2:
	return Vector2(v.x, v.y) / (maxf(-v.z, 0.01) * tan(deg_to_rad(FOV * 0.5)))


# --- Prüfungen ---

func _sizes() -> void:
	print("== Größe der Hände im Bild (Prozent der Bildhöhe: Handgelenk bis Knöchel, davon sichtbar; Faust = Knöchel und Finger)")
	hands.guard_time = 0.0
	_step(150)
	var rest := maxf(_visible(0), _visible(1))
	print("     Ruhe:    links %.1f / %.1f   rechts %.1f / %.1f" % [_height(0), _visible(0), _height(1), _visible(1)])
	hands.guard_time = 99.0
	_step(150)
	var guard := [_fist(0), _fist(1)]
	var whole := maxf(_height(0), _height(1))
	print("     Deckung: links %.1f / %.1f   rechts %.1f / %.1f   Faust %.1f" % [_height(0), _visible(0), _height(1), _visible(1), _fist(1)])
	_step(60, 0.0, true)
	var block := [_fist(0), _fist(1)]
	print("     Block:   links %.1f / %.1f   rechts %.1f / %.1f   Faust %.1f" % [_height(0), _visible(0), _height(1), _visible(1), _fist(1)])
	_step(1)
	hands.guard_time = 0.0
	_step(150)
	ok(rest <= 5.0, "Ruhe: von den Händen sind höchstens 5 %% der Bildhöhe zu sehen (%.1f)" % rest)
	ok(whole <= 22.0, "Deckung: ganze Hand bis zum Handgelenk höchstens 22 %% der Bildhöhe (%.1f)" % whole)
	for i in 2:
		ok(guard[i] >= 8.0 and guard[i] <= 16.0, "Deckung %s: Knöchel und Finger 8 bis 16 %% der Bildhöhe (%.1f)" % [["links", "rechts"][i], guard[i]])
		ok(block[i] >= 8.0 and block[i] <= 18.0, "Block %s: Knöchel und Finger 8 bis 18 %% der Bildhöhe (%.1f)" % [["links", "rechts"][i], block[i]])


## Einen Schlag Bild für Bild laufen lassen. Gibt die Spur zurück: [{t, k (Knöchel im Bild), v (im Raum), z, cam}].
func _trace(kind: String, side: int, land: bool, depth := 0.0) -> Dictionary:
	hands.guard_time = 99.0
	_step(150)
	contacts.clear()
	var start := clock
	var total := hands.punch(side, kind, 1.0 if kind == "heavy" else 0.0, depth)
	var out := {"samples": [], "contact": {}, "total": total, "size": 0.0}
	for n in 90:
		clock += DT
		hands.update_motion(DT, 0.0, 0.0, false)
		var v := _knuckles(side)
		(out["samples"] as Array).append({"t": clock - start, "v": v, "k": _screen(v), "cam": hands.cam_rot, "live": hands.punch_t >= 0.0})
		if contacts.size() == 1 and (out["contact"] as Dictionary).is_empty():
			out["contact"] = {"t": clock - start, "v": v, "k": _screen(v), "n": n}
			out["size"] = _height(side)
			out["wide"] = maxf(_outline(side).size.x, _outline(side).size.y) * 50.0
			if land:
				hands.strike_landed(1.0)
	out["count"] = contacts.size()
	return out


func _strikes() -> void:
	print("== Schläge: Treffer am Fadenkreuz, im Trefferbild")
	for kind in ["jab", "cross", "hook", "upper", "heavy"]:
		var side := int(HandFight.data(kind)["side"])
		var tr := _trace(kind, side, true)
		var c: Dictionary = tr["contact"]
		ok(int(tr["count"]) == 1 and not c.is_empty(), "%s: genau ein Treffer wird gemeldet (%d)" % [kind, tr["count"]])
		if c.is_empty():
			continue
		var want := HandFight.hit_time(kind)
		ok(float(c["t"]) >= want - 0.001 and float(c["t"]) < want + DT + 0.001, "%s: Treffer nach %.0f ms (Daten %.0f ms, höchstens ein Bild später)" % [kind, float(c["t"]) * 1000.0, want * 1000.0])
		var off := (c["k"] as Vector2).length() * 50.0
		ok(off <= 6.0, "%s: Knöchel im Trefferbild am Fadenkreuz (%.1f %% der Bildhöhe daneben)" % [kind, off])
		ok(float(tr["wide"]) >= 9.0 and float(tr["wide"]) <= 26.0, "%s: Faust im Trefferbild 9 bis 26 %% der Bildhöhe (%.1f)" % [kind, tr["wide"]])
		ok(want >= 0.1 and want <= 0.2, "%s: schnell genug (%.0f ms bis zum Treffer)" % [kind, want * 1000.0])
	# Trefferpunkt in anderer Tiefe: bleibt am Fadenkreuz
	for depth in [0.3, 0.5, 0.7, 2.0]:
		var tr2 := _trace("cross", 1, true, depth)
		var k: Vector2 = (tr2["contact"] as Dictionary).get("k", Vector2(9, 9))
		var z := -((tr2["contact"] as Dictionary).get("v", Vector3.ZERO) as Vector3).z
		ok(k.length() * 50.0 <= 8.0 and z > 0.35 and z < 0.85, "Ziel in %.1f m Tiefe: Faust am Fadenkreuz (%.1f %%), Tiefe %.2f m" % [depth, k.length() * 50.0, z])


func _paths() -> void:
	print("== Bahnen: Jab, Cross, Haken, Aufwärtshaken und schwerer Schlag sehen verschieden aus")
	var way := {}
	for kind in ["jab", "cross", "hook", "upper", "heavy"]:
		# alle auf die rechte Seite gedreht, damit nur die Form der Bahn zählt
		var side := int(HandFight.data(kind)["side"])
		var m := Vector2(-1.0 if side == 0 else 1.0, 1.0)
		var tr := _trace(kind, side, true)
		var n := int((tr["contact"] as Dictionary)["n"])
		var pts: Array = []
		var back := 0.0
		var z0 := ((tr["samples"] as Array)[0]["v"] as Vector3).z
		for i in n + 1:
			var s: Dictionary = (tr["samples"] as Array)[i]
			pts.append((s["k"] as Vector2) * m)
			back = maxf(back, (s["v"] as Vector3).z - z0)
		way[kind] = pts
		ok(back > 0.02 or kind == "upper", "%s: holt aus (Faust geht %.0f mm zurück)" % [kind, back * 1000.0])
		# das Trefferbild selbst ist auf die Trefferzeit geklemmt (kürzerer Schritt): das volle Bild davor zählt
		var last: Vector3 = (tr["samples"] as Array)[n - 1]["v"]
		var prev: Vector3 = (tr["samples"] as Array)[n - 2]["v"]
		var speed := last.distance_to(prev) / DT
		ok(speed > 2.0, "%s: schnellt vor (%.1f m/s im Bild vor dem Treffer)" % [kind, speed])
	var kinds := way.keys()
	for a in kinds.size():
		for b in range(a + 1, kinds.size()):
			if kinds[a] == "jab" and kinds[b] == "cross":
				continue                          # beide gerade: der Unterschied ist die Hand
			var d := _path_gap(way[kinds[a]], way[kinds[b]])
			ok(d > 5.0, "%s und %s: Bahnen liegen bis zu %.0f %% der Bildhöhe auseinander" % [kinds[a], kinds[b], d])
	var hk: Array = way["hook"]
	var up: Array = way["upper"]
	ok((hk[hk.size() - 2] as Vector2).x > 0.1 and absf((hk[hk.size() - 2] as Vector2).y) < 0.25, "Haken: kommt von der Seite (letztes Bild vor dem Treffer bei %s)" % hk[hk.size() - 2])
	ok((up[up.size() - 3] as Vector2).y < -0.15, "Aufwärtshaken: kommt von unten (zwei Bilder vor dem Treffer bei %s)" % up[up.size() - 3])


## Größter Abstand zweier Bahnen in Prozent der Bildhöhe (jeder Punkt gegen den nächsten der anderen Bahn).
func _path_gap(a: Array, b: Array) -> float:
	var worst := 0.0
	for p in a:
		var near := 99.0
		for i in b.size() - 1:
			near = minf(near, (p as Vector2).distance_to(Geometry2D.get_closest_point_to_segment(p, b[i], b[i + 1])))
		worst = maxf(worst, near)
	return worst * 50.0


func _miss_and_stop() -> void:
	print("== Treffer hält kurz, Fehlschlag geht durch, danach zurück in die Deckung")
	for kind in ["jab", "cross", "hook", "upper", "heavy"]:
		var side := int(HandFight.data(kind)["side"])
		var hit := _trace(kind, side, true)
		var miss := _trace(kind, side, false)
		var n := int((hit["contact"] as Dictionary)["n"])
		var hv: Vector3 = (hit["contact"] as Dictionary)["v"]
		var stay := 0.0
		for i in range(n, n + 3):
			stay = maxf(stay, ((hit["samples"] as Array)[i]["v"] as Vector3).distance_to(hv))
		var through := 0.0
		for i in range(n, n + 6):
			through = maxf(through, ((miss["samples"] as Array)[i]["v"] as Vector3).distance_to(hv))
		ok(stay < 0.07 and through > stay * 0.9 + 0.02, "%s: Treffer hält die Faust (%.0f mm in 3 Bildern), der Fehlschlag läuft %.0f mm weiter" % [kind, stay * 1000.0, through * 1000.0])
		var end: Vector3 = (hit["samples"] as Array)[89]["v"]
		var home: Vector3 = (miss["samples"] as Array)[89]["v"]
		ok(end.distance_to(home) < 0.03, "%s: beide enden in der Deckung (%.0f mm auseinander)" % [kind, end.distance_to(home) * 1000.0])
		var len_hit := _live_time(hit)
		var len_miss := _live_time(miss)
		ok(len_miss > float(HandFight.data(kind)["len"]) and len_hit < 0.85, "%s: Dauer Treffer %.2f s, Fehlschlag %.2f s" % [kind, len_hit, len_miss])


func _live_time(tr: Dictionary) -> float:
	var t := 0.0
	for s in tr["samples"]:
		if s["live"]:
			t = float(s["t"])
	return t


func _weapons() -> void:
	print("== Schläger und Messer: Bild und Schaden im selben Moment")
	for id in ["bat", "knife"]:
		var m: Dictionary = WeaponDefs.get_def(id)["melee"]
		var wind := float(m["windup"])
		var hit := float(HandsBalance.SWING_TIMES[id]) * float(HandsBalance.SWING_HIT_AT[id])
		ok(absf(wind - hit) < 0.002, "%s: Trefferbild %.0f ms, Schaden %.0f ms" % [id, hit * 1000.0, wind * 1000.0])
		hands.set_weapon(id)
		_step(90)
		swing_hits.clear()
		var start := clock
		hands.swing(id)
		var tip := hands.weapon_node.find_child("Muzzle", true, false) as Node3D
		var where := Vector2(9, 9)
		var seen := 0.0
		var home := cam.global_transform.affine_inverse() * tip.global_position
		for n in 80:
			_step(1)
			if swing_hits.size() == 1 and seen == 0.0:
				seen = clock - start
				where = _screen(cam.global_transform.affine_inverse() * tip.global_position)
				hands.swing_landed(1.0)
		ok(swing_hits.size() == 1 and seen >= hit - 0.001 and seen < hit + DT + 0.001, "%s: Treffer einmal gemeldet, nach %.0f ms" % [id, seen * 1000.0])
		ok(where.length() * 50.0 < 14.0, "%s: Spitze im Trefferbild nahe am Fadenkreuz (%.0f %% der Bildhöhe daneben)" % [id, where.length() * 50.0])
		ok((cam.global_transform.affine_inverse() * tip.global_position).distance_to(home) < 0.05, "%s: danach wieder in Bereitschaft" % id)
		# So schnell, wie der Spieler schlagen darf, darf auch die Bewegung wieder beginnen
		hands.swing(id)
		var cd := float(m["cooldown"])
		var t := 0.0
		while t < cd:
			_step(1)
			t += DT
			if swing_hits.size() == 2 and t < hit + DT * 1.5:
				hands.swing_landed(1.0)
		ok(hands.swing(id) > 0.0, "%s: nach dem Cooldown (%.2f s) beginnt der nächste Hieb auch im Bild" % [id, cd])
		_step(80)
		hands.set_weapon("")
		_step(60)


## Größte Sprünge zwischen zwei Bildern bei allen Übergängen. Schläge dürfen schnell sein (`FAST` je Bild), Übergänge nicht springen.
func _jumps() -> void:
	print("== Keine Sprünge zwischen zwei Bildern, nichts zu nah an der Kamera")
	var fast := 0.34          # m je Bild (1/60 s): der schnellste Schlag
	var rng := RandomNumberGenerator.new()
	rng.seed = 56
	var worst := 0.0
	var where := ""
	var near := 9.0
	var near_at := ""
	var turn := 0.0
	var turn_at := ""
	var cases := {
		"Ruhe zu Deckung": [func() -> void: hands.guard_time = 99.0, 0.0, false],
		"Deckung zu Ruhe": [func() -> void: hands.guard_time = 0.0, 0.0, false],
		"Block": [func() -> void: pass, 0.0, true],
		"Block endet": [func() -> void: pass, 0.0, false],
		"Rennen": [func() -> void: pass, 7.4, false],
		"Rennen und Jab": [func() -> void: hands.punch(0, "jab"), 7.4, false],
		"Schlag aus der Ruhe": [func() -> void: hands.punch(1, "cross"), 0.0, false],
		"Ausholen": [func() -> void: hands.set_charge(1.0), 0.0, false],
		"schwer": [func() -> void:
			hands.set_charge(0.0)
			hands.punch(1, "heavy", 1.0), 0.0, false],
		"Schubsen": [func() -> void: hands.shove(), 0.0, false],
		"Schläger ziehen": [func() -> void: hands.set_weapon("bat"), 0.0, false],
		"Hieb": [func() -> void: hands.swing("bat"), 0.0, false],
		"wegstecken": [func() -> void: hands.set_weapon(""), 0.0, false],
	}
	for name in cases:
		var c: Array = cases[name]
		if name == "Schlag aus der Ruhe":
			hands.guard_time = 0.0
			_step(150)
		var r := _watch(c[0], float(c[1]), bool(c[2]), 40)
		if float(r["jump"]) > worst:
			worst = float(r["jump"])
			where = name
		if float(r["near"]) < near:
			near = float(r["near"])
			near_at = name
		if float(r["turn"]) > turn:
			turn = float(r["turn"])
			turn_at = name
	ok(worst < fast, "Weg der Knöchel je Bild höchstens %.0f mm (größter %.0f mm: %s)" % [fast * 1000.0, worst * 1000.0, where])
	ok(turn < 75.0, "Drehung der Hand je Bild höchstens 75 Grad (größte %.0f: %s)" % [turn, turn_at])
	ok(near > 0.16, "keine Hand näher als 16 cm an der Kamera, solange sie im Bild ist (%.2f m: %s)" % [near, near_at])
	# Zufallsfolge: Schläge mitten in Schlägen, Block dazwischen, Treffer und Fehlschläge
	_calm()
	var kinds := ["jab", "cross", "hook", "upper", "heavy", "shove", "throw"]
	var w2 := 0.0
	var w2_at := ""
	var good := true
	for n in 160:
		var kind: String = kinds[rng.randi() % kinds.size()]
		var side := rng.randi() % 2
		var land := rng.randf() < 0.5
		contacts.clear()
		hands.punch(side, kind, rng.randf(), rng.randf_range(0.0, 1.0))
		var frames := rng.randi_range(3, 34)
		var blocked := rng.randf() < 0.2
		for f in frames:
			var before := [_knuckles(0), _knuckles(1)]
			_step(1, rng.randf_range(0.0, 7.4) if n % 5 == 0 else 0.0, blocked and f > frames / 2)
			if contacts.size() == 1 and land:
				hands.strike_landed(1.0)
				contacts.append({})
			for i in 2:
				var after := _knuckles(i)
				good = good and after.is_finite()
				var d := after.distance_to(before[i])
				if d > w2:
					w2 = d
					w2_at = "%s, Bild %d" % [kind, f]
	ok(good, "Zufallsfolge aus 160 Schlägen: keine ungültigen Zahlen")
	ok(w2 < fast, "Zufallsfolge: Weg je Bild höchstens %.0f mm (größter %.0f mm: %s)" % [fast * 1000.0, w2 * 1000.0, w2_at])
	# Umsehen: ein Ruck um 60 Grad in 0,1 s, die Hände laufen nach und kommen wieder
	_calm()
	hands.guard_time = 99.0
	_step(150)
	var still := _screen(_knuckles(1))
	var lag := 0.0
	var prev := still
	var step_max := 0.0
	for n in 90:
		if n < 6:
			cam.rotate_y(deg_to_rad(10.0))
		_step(1)
		var k := _screen(_knuckles(1))
		lag = maxf(lag, absf(k.x - still.x))
		step_max = maxf(step_max, k.distance_to(prev))
		prev = k
	ok(lag * 50.0 > 0.8 and lag * 50.0 < 12.0, "Umsehen: die Hände laufen nach (%.1f %% der Bildhöhe)" % (lag * 50.0))
	ok(prev.distance_to(still) * 50.0 < 1.5, "Umsehen: danach stehen sie wieder richtig (%.1f %%)" % (prev.distance_to(still) * 50.0))
	ok(step_max * 50.0 < 4.0, "Umsehen: ohne Ruck (%.1f %% je Bild)" % (step_max * 50.0))
	cam.rotation = Vector3.ZERO
	_calm()


func _watch(begin: Callable, move: float, block: bool, n: int) -> Dictionary:
	var out := {"jump": 0.0, "near": 9.0, "turn": 0.0}
	var before := [_knuckles(0), _knuckles(1)]
	var rot := [_rot(0), _rot(1)]
	begin.call()
	for f in n:
		_step(1, move, block)
		for i in 2:
			var k := _knuckles(i)
			var q := _rot(i)
			out["jump"] = maxf(float(out["jump"]), k.distance_to(before[i]))
			out["turn"] = maxf(float(out["turn"]), rad_to_deg((rot[i] as Quaternion).angle_to(q)))
			before[i] = k
			rot[i] = q
			var s := _outline(i)
			if s.end.y > -1.0 and s.position.x < 1.9 and s.end.x > -1.9:
				for p in _points(i):
					out["near"] = minf(float(out["near"]), (p[0] as Vector3).length())
	return out


func _rot(i: int) -> Quaternion:
	var sk := hands.skeletons[i] as Skeleton3D
	return ((cam.global_transform.affine_inverse() * sk.global_transform).basis * sk.get_bone_global_pose(0).basis).orthonormalized().get_rotation_quaternion()


func _camera() -> void:
	print("== Kamera: geht dosiert mit und kommt zur Ruhe")
	for kind in ["jab", "cross", "hook", "upper", "heavy"]:
		var tr := _trace(kind, int(HandFight.data(kind)["side"]), true)
		var top := 0.0
		var step := 0.0
		var prev := Vector3.ZERO
		for s in tr["samples"]:
			var c: Vector3 = s["cam"]
			top = maxf(top, c.length())
			step = maxf(step, c.distance_to(prev))
			prev = c
		ok(top > 0.3 and top < 7.0 and step < 2.5, "%s: höchstens %.1f Grad, je Bild %.1f Grad" % [kind, top, step])
		ok(prev.length() < 0.05, "%s: danach wieder gerade (%.3f Grad)" % [kind, prev.length()])
	_calm()
	ok(hands.cam_rot.length() < 0.01 and hands.cam_pos.length() < 0.001, "in Ruhe bewegt sich die Kamera nicht (%.4f Grad, %.5f m)" % [hands.cam_rot.length(), hands.cam_pos.length()])
	hands.lean(1.0, 0.22)
	var roll := 0.0
	for n in 60:
		_step(1)
		roll = maxf(roll, absf(hands.cam_rot.z))
	ok(roll > 1.0 and roll < 7.0 and hands.cam_rot.length() < 0.1, "Ausweichen: der Kopf legt sich %.1f Grad und kommt zurück" % roll)


func _chain() -> void:
	print("== Reihe der Tipp-Schläge")
	ok(is_equal_approx(HandFight.CHAIN_WINDOW, ActionsBalance.COMBO_WINDOW), "gleiches Zeitfenster wie die Schlagkombination (%.1f s)" % HandFight.CHAIN_WINDOW)
	var swap := true
	var strong := true
	for i in HandFight.CHAIN.size():
		var c: Array = HandFight.CHAIN[i]
		swap = swap and int(c[0]) != int((HandFight.CHAIN[(i + 1) % HandFight.CHAIN.size()] as Array)[0])
		strong = strong and ((String(c[1]) in ["hook", "upper"]) == (i % 3 == 2))
	ok(swap, "links und rechts wechseln sich ab")
	ok(strong, "jeder dritte (der stärkere) ist ein Haken oder Aufwärtshaken")
	for kind in HandFight.STRIKES:
		var d := HandFight.data(kind)
		ok(float(d["wind"]) < float(d["hit"]) and float(d["hit"]) < float(d["len"]) and float(d["len"]) <= 0.7, "%s: Zeiten in Reihenfolge" % kind)
