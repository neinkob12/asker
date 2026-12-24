extends SceneTree
## Prüft die neue Bewegung der Ego-Hände (Auftrag 59, `HandMotion`): godot --headless --path godot --script tools/check_ego.gd
## Kein Sprung bei Unterbrechungen, Magazin sitzt in der Hand, Visier und Fadenkreuz treffen sich, Wurf und Schläge treffen zur alten Zeit,
## „Kamerabewegung: aus“ hält die Kamera ganz still, unsinnige Zeitschritte vergiften nichts.

const DT := 1.0 / 60.0
var checks := 0
var errors := 0
var hands: Hands
var cam: Camera3D
var bob := 0.0
var jump := 0.0                      # größter Weg einer Hand in einem Bild (m)
var blocked := false                 # Deckung gehalten
var turn := 0.0                      # größte Drehung (Grad)


func ok(v: bool, text: String) -> void:
	checks += 1
	if not v:
		errors += 1
	print("  %s %s" % ["OK    " if v else "FEHLER", text])


## Ort aus Sicht des Ziels statt des Bildes: Die Kamera dreht im Schlag mit, das Ziel bleibt stehen (`HandBox._aim`).
func _aimed(v: Vector3) -> Vector3:
	return Basis.from_euler(hands.cam_rot * (PI / 180.0)) * v + hands.cam_pos if HandBox.enabled() else v


func _step(n: int, speed := 0.0) -> void:
	for k in n:
		if speed > 0.5:
			bob += DT * speed / 1.8 * TAU
		var p := [hands.arms[0].position, hands.arms[1].position]
		var q := [hands.arms[0].quaternion, hands.arms[1].quaternion]
		hands.update_motion(DT, speed, bob, blocked)
		for i in 2:
			jump = maxf(jump, (hands.arms[i].position - (p[i] as Vector3)).length())
			turn = maxf(turn, rad_to_deg((q[i] as Quaternion).angle_to(hands.arms[i].quaternion)))


func _fresh() -> void:
	jump = 0.0
	turn = 0.0


func _initialize() -> void:
	HandMotion.force(true)
	cam = Camera3D.new()
	root.add_child(cam)
	hands = Hands.new()
	cam.add_child(hands)
	hands.variation = false
	await process_frame
	ok(hands.motion != null and HandFight.neu, "Schalter an: neue Bewegung läuft")
	print("== Pistole")
	hands.set_weapon("pistol")
	_step(5)
	ok(not hands.weapon_node.visible or hands._draw_cur > 0.12, "Ziehen: erst greifen, dann ist die Waffe zu sehen")
	_step(25)
	ok(hands._draw_cur >= 1.0, "Ziehen dauert so lange wie bisher")
	_step(40)
	_fresh()
	_step(60)
	ok(jump < 0.0006, "Ruhig halten: nur Atem (%.2f mm je Bild)" % (jump * 1000.0))
	hands.aim_amount = 1.0
	_step(9)
	ok(hands.motion.aim > 0.85, "Zielen: nach 0,15 s im Visier (%.2f)" % hands.motion.aim)
	_step(40)
	hands.motion._breath = 0.95
	var m := hands.weapon_node.get_node("Muzzle") as Node3D
	var mp := cam.to_local(m.global_position)
	ok(absf(mp.x) < 0.006 and mp.y < 0.0 and mp.y > -0.05, "Visier: Mündung in der Bildmitte (%.4f, %.4f)" % [mp.x, mp.y])
	hands.aim_amount = 0.0
	_step(40)
	print("== Rennen")
	_step(120, 7.4)
	ok(hands.motion.run > 0.95, "Rennen: Waffe gesenkt")
	hands.fire_kick(0.055)
	_step(7, 7.4)
	ok(hands.motion.run < 0.2, "Schuss im Rennen: Waffe nach 0,12 s oben (%.2f)" % hands.motion.run)
	_step(90)
	print("== Nachladen")
	_fresh()
	var held := 0.0
	var dropped := false
	for k in 97:
		hands.set_reload(k / 96.0)
		_step(1)
		var t := hands.motion.reload_t
		var mag: MeshInstance3D = hands._parts["Mag"]
		dropped = dropped or (hands.motion._mag != null and hands.motion._mag.visible)
		if t > HandMotion.MAG_SEEN and t < HandMotion.MAG_IN:
			held = maxf(held, (mag.global_position - hands.arms[0].global_position).length())
	ok(dropped, "Leeres Magazin fällt heraus")
	ok(held > 0.02 and held < 0.24, "Neues Magazin sitzt in der linken Hand (höchstens %.3f m vom Handgelenk)" % held)
	ok(jump < 0.09, "Nachladen: kein Sprung (%.3f m je Bild)" % jump)
	hands.set_reload(-1.0)
	_step(30)
	_fresh()
	for k in 40:
		hands.set_reload(k / 96.0)
		_step(1)
	var before := jump
	hands.set_reload(-1.0)
	_fresh()
	_step(20)
	ok(jump < maxf(before, 0.05), "Nachladen abgebrochen: Hände gleiten zurück (%.3f m je Bild)" % jump)
	_fresh()
	hands.set_weapon("")
	_step(6)
	hands.set_weapon("pistol")
	_step(30)
	ok(jump < 0.13, "Wegstecken und sofort wieder ziehen: kein Sprung (%.3f m je Bild)" % jump)
	hands.set_weapon("")
	_step(60)
	print("== Schläge und Wurf")
	for kind in HandFight.STRIKES_NEW:
		var a: Dictionary = HandFight.STRIKES[kind]
		var b: Dictionary = HandFight.STRIKES_NEW[kind]
		if kind != "throw":
			ok(is_equal_approx(a["at"][1], b["at"][1]) and is_equal_approx(a["push"], b["push"]) and a["dir"] == b["dir"], "%s: Trefferzeit und Wirkung wie bisher" % kind)
			ok(float(b["at"][4]) - float(a["at"][4]) < 0.045, "%s: kaum länger (%.2f s)" % [kind, float(b["at"][4])])
		_fresh()
		var hit := [Vector3.INF]
		var cb := func(_k: String, s: int, _p: float) -> void: hit[0] = _aimed(cam.to_local(hands.arms[s].global_transform * Hands.knuckle()))
		hands.strike_contact.connect(cb)
		hands.punch(int(b["side"]), kind)
		_step(60)
		hands.strike_contact.disconnect(cb)
		var at: Vector3 = hit[0]
		ok(at != Vector3.INF and (kind in ["throw", "body"] or Vector2(at.x, at.y).length() < 0.05), "%s: im Trefferbild steht die Faust am Fadenkreuz (%.3f, %.3f)" % [kind, at.x, at.y])
		ok(jump < 0.24, "%s: kein Sprung (%.3f m je Bild)" % [kind, jump])
	print("== Gelenkkette: Der Arm bleibt ein Arm, die Faust geht nicht durch die Deckungshand")
	for kind in HandPunch.KEYS:
		for side in 2:
			for land in 2:
				var near := 9.0
				var near_t := 0.0
				var bend := 0.0
				var bend_t := 0.0
				var lens := Vector2(9.0, 0.0)
				var cb2 := func(_k: String, _s: int, _p: float) -> void:
					if land == 1:
						hands.strike_landed()
				hands.strike_contact.connect(cb2)
				hands.punch(side, kind)
				for n in 60:
					_step(1)
					if hands.punch_t < 0.0:
						break
					var j := hands.arm_joints(side)
					var other: Transform3D = hands.arms[1 - side].transform
					var fist := other * (Hands.knuckle() * 0.55)                    # Mitte der Deckungsfaust
					var mine: Vector3 = hands.arms[side].transform * (Hands.knuckle() * 0.55)
					var d := minf(mine.distance_to(fist), Geometry3D.get_closest_point_to_segment(fist, j[2], j[1]).distance_to(fist))
					if d < near:
						near = d
						near_t = n / 60.0
					var b2 := rad_to_deg((-hands.arms[side].transform.basis.z).angle_to(j[2] - j[1]))
					if b2 > bend:
						bend = b2
						bend_t = n / 60.0
					var up := j[0].distance_to(j[1])
					var at: Array = HandFight.data(kind)["at"]
					if n / 60.0 > float(at[0]) and n / 60.0 < float(at[2]):          # in der Deckung liegt die Schulter weiter hinten, außerhalb des Bildes
						lens = Vector2(minf(lens.x, up), maxf(lens.y, up))
				_step(60)
				hands.strike_contact.disconnect(cb2)
				var who := "%s %s%s" % [kind, ["links", "rechts"][side], ", Treffer" if land == 1 else ""]
				ok(near > 0.085, "%s: %.0f mm zwischen Faust und Deckungshand (bei %.2f s)" % [who, near * 1000.0, near_t])
				ok(bend < 40.0, "%s: Handgelenk höchstens %.0f° geknickt (bei %.2f s)" % [who, bend, bend_t])
				ok(lens.x > 0.24 and lens.y < (0.51 if HandBox.enabled() else 0.37), "%s: Oberarm bleibt gleich lang (%.2f bis %.2f m)" % [who, lens.x, lens.y])
	print("== Kamera")
	var shake := 0.0
	for stage in 3:
		HandMotion.comfort = stage
		_step(60)
		var top := 0.0
		for k in 90:
			_step(1, 7.4)
			top = maxf(top, maxf(hands.cam_rot.length(), hands.cam_pos.length() * 20.0))
		hands.land_kick(1.0)
		hands.motion.hurt(Vector3(1, 0, -1))
		for k in 60:
			_step(1)
			top = maxf(top, hands.cam_rot.length())
		if stage == 0:
			ok(top < 0.0001, "Kamerabewegung aus: Kamera steht ganz still")
		else:
			ok(top > shake and top < 7.0, "Stufe %d: höchstens %.1f°" % [stage, top])
		shake = top
	_step(120)
	ok(hands.cam_rot.length() < 0.05 and hands.cam_pos.length() < 0.003, "Kamera kommt zur Ruhe")
	HandMotion.comfort = 2
	print("== Übrige Schusswaffen")
	for g in [["revolver", 3.1, 1], ["smg", 2.1, 1], ["shotgun", 0.55, 4]]:
		hands.set_weapon(g[0])
		_step(70)
		_fresh()
		for r in int(g[2]):
			var n := int(float(g[1]) / DT)
			for k in n:
				hands.reload_progress = float(k) / n
				_step(1)
		hands.reload_progress = -1.0
		_step(50)
		ok(jump < 0.1, "%s, Nachladen: kein Sprung (%.3f m je Bild)" % [g[0], jump])
		_fresh()
		for k in 5:
			hands.fire_kick(0.05)
			_step(6)
		_step(90)
		ok(jump < 0.13 and hands.motion.sane(), "%s, Schüsse: kein Sprung (%.3f m je Bild)" % [g[0], jump])
		ok(not hands.motion.loading.loader.visible and not hands.motion.loading.shell.visible if hands.motion.loading.loader != null else true, "%s: keine Patrone bleibt in der Luft" % g[0])
	print("== Schläger und Messer")
	for w in HandSwing.SWINGS:
		hands.set_weapon(w)
		_step(80)
		var home := hands.weapon_node.global_transform
		var dur := float((HandsBalance.SWING_TIMES as Dictionary)[w])
		for landed in [false, true]:
			_fresh()
			for path in 3:
				hands.swing("")
				for k in int(dur / DT) + 3:
					_step(1)
					if landed and hands.swing_t >= hands._swing_hit_at() and not hands._swing_landed and hands.swing_t < 0.9:
						hands.swing_landed(1.0)
			ok(jump < 0.26, "%s, drei Hiebe %s: kein Sprung (%.3f m je Bild)" % [w, "mit Treffer" if landed else "ins Leere", jump])
			_step(90)
			ok(hands.weapon_node.global_transform.origin.distance_to(home.origin) < 0.02, "%s: danach wieder in Ruhe" % w)
		var keys: Array = HandSwing.keys_of(w, "fore", true)
		var prev := HandSwing.frame(w, "fore", 0.0, false)
		var worst := 0.0
		for k in int(dur * 240.0):
			var now := HandSwing.frame(w, "fore", float(k) / 240.0, false)
			worst = maxf(worst, now.origin.distance_to(prev.origin))
			prev = now
		ok(worst < 0.06 and keys.size() >= 4, "%s: die Bahn ist überall stetig (%.3f m je 1/240 s)" % [w, worst])
	print("== Alltag")
	hands.set_weapon("")
	_step(80)
	hands.start_phone()
	_step(3)
	ok(not hands.prop_phone.visible, "Handy: erst greift die Hand in die Tasche")
	_step(40)
	ok(hands.prop_phone.visible, "Handy: liegt in der Hand")
	hands.stop_phone()
	ok(hands.prop_phone.visible and not hands.is_busy(), "Handy weg: die Hand ist sofort frei, das Handy geht sichtbar in die Tasche")
	_step(20)
	ok(not hands.prop_phone.visible, "Handy ist eingesteckt")
	_fresh()
	hands.start_handover(1.5, true)
	var seen := ""
	for k in 130:
		_step(1)
		var now := "Ware" if hands.prop_goods.visible else ("Geld" if hands.prop_cash.visible else "-")
		if not seen.ends_with(now):
			seen += now
	ok(seen == "-Ware-Geld-", "Handel: Ware hin, leere Hand, Geld zurück, eingesteckt (%s)" % seen)
	ok(jump < 0.13, "Handel: kein Sprung (%.3f m je Bild)" % jump)
	hands.start_joint(3.2)
	_step(100)
	ok(hands.prop_joint.visible and hands.motion.daily.glow > 0.8, "Joint: glimmt beim Zug")
	_step(120)
	ok(not hands.prop_joint.visible, "Joint ist weg")
	_smoke_all()
	hands.start_phone()
	_step(30)
	hands.punch(1)
	ok(not hands.prop_phone.visible, "Schlag mit Handy: Handy sofort weg")
	_step(600)
	ok(hands.mode == Hands.Mode.REST, "Nach dem Schlag gehen die Hände wieder herunter")
	var far := 0.0
	_fresh()
	var low: Vector3 = hands.arms[1].position
	hands.motion.daily.reach()
	for k in 40:
		_step(1)
		far = maxf(far, hands.arms[1].position.distance_to(low))
	ok(far > 0.12 and jump < 0.13, "Zugreifen mit leerer Hand: %.2f m nach vorn ohne Sprung (%.3f)" % [far, jump])
	for w in [["pistol", true], ["knife", true], ["shotgun", false], ["bat", false]]:
		hands.set_weapon(w[0])
		_step(80)
		_fresh()
		var rest: Vector3 = hands.arms[0].position
		hands.motion.daily.reach()
		far = 0.0
		for k in 50:
			_step(1)
			far = maxf(far, hands.arms[0].position.distance_to(rest))
		ok((far > 0.12) == bool(w[1]) and jump < 0.13, "Zugreifen mit %s: Linke %s (%.2f m)" % [w[0], "greift" if w[1] else "bleibt an der Waffe", far])
	print("== Robust")
	hands.set_weapon("pistol")
	for d in [0.25, 0.0, 0.2, 0.001, 0.25]:
		hands.update_motion(d, 7.0, bob, false)
		hands.fire_kick(0.05)
	ok(hands.motion.sane() and hands.arms[1].position.is_finite(), "Lange Ruckler: alles endlich")
	hands.motion._s["kick_r"][0] = Vector3(NAN, 0, 0)
	_step(3)
	ok(hands.motion.sane() and hands.arms[1].position.is_finite(), "NaN in einer Feder heilt")
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)


## Rauchen (Auftrag 66): Mundstück am Mund, Flamme an der Spitze, Finger am Joint, kein Sprung, Züge, Kürzer-Werden, Abbruch.
func _smoke_all() -> void:
	print("== Rauchen")
	for which: String in ["stand", "down"]:
		hands.set_weapon("")
		_step(60)
		var drags: Array[int] = []
		var ends: Array[bool] = []
		var on_drag := func(n: int, _of: int) -> void: drags.append(n)
		var on_end := func(full: bool) -> void: ends.append(full)
		hands.smoke.dragged.connect(on_drag)
		hands.smoke.ended.connect(on_end)
		_fresh()
		var len := hands.start_smoke(which)
		ok(len > 0.0 and not hands.is_busy(), "%s: dauert %.1f s, Hände gelten als frei" % [which, len])
		var plan: Dictionary = hands.smoke.plan
		var mouth := 0.0
		var flame := 0.0
		var lift := INF
		var touch := {0: 99, 1: 99}
		var deep := {0: 0.0, 1: 0.0}
		var wrist := 0.0
		var size0 := hands.to_local(hands.smoke.mouthpiece()).distance_to(hands.to_local(hands.smoke.ember()))
		var size1 := size0
		var flames := 0
		for k in int(len / DT) + 3:
			_step(1)
			var t := hands.smoke.t
			if t < 0.0:
				break
			for d: Array in plan["drags"]:
				if t > float(d[0]) + 0.03 and t < float(d[1]) - 0.03:
					mouth = maxf(mouth, cam.to_local(hands.smoke.mouthpiece()).distance_to(HandSmoke.MOUTH))
			if hands.smoke.flame > 0.9:
				flames += 1
				flame = maxf(flame, hands.smoke._flame_foot().distance_to(hands.smoke.ember()))
			if t > float(plan["mouth"]) and t < float(plan["flick"]) - 0.25:
				size1 = hands.to_local(hands.smoke.mouthpiece()).distance_to(hands.to_local(hands.smoke.ember()))
				lift = minf(lift, -cam.to_local(hands.smoke.ember()).z)
				if k % 6 == 0:
					wrist = maxf(wrist, maxf(hands.wrist_over[0], hands.wrist_over[1]))
					for r: Dictionary in hands.grip_report():
						if int(r["hand"]) == 1 or (t > float(plan["light"]) and t < float(plan["drags"][0][0])):
							touch[int(r["hand"])] = mini(touch[int(r["hand"])], int(r["touching"]))
							deep[int(r["hand"])] = maxf(deep[int(r["hand"])], float(r["depth_mm"]))
		hands.smoke.dragged.disconnect(on_drag)
		hands.smoke.ended.disconnect(on_end)
		ok(mouth < 0.01, "%s: Mundstück bei jedem Zug am Mund (%.1f mm daneben)" % [which, mouth * 1000.0])
		ok(flames > 10 and flame < 0.022, "%s: Flamme steht an der Spitze (%.0f mm, %d Bilder)" % [which, flame * 1000.0, flames])
		var gaps := _joint_gaps()
		ok(gaps[0] < 4.0 and gaps[1] < 4.0 and gaps[0] > -4.0 and gaps[1] > -4.0 and deep[1] <= 8.0, "%s: Joint klemmt zwischen Zeige- und Mittelfinger (Abstand %.1f und %.1f mm)" % [which, gaps[0], gaps[1]])
		ok(touch[0] >= 3 and touch[0] < 99 and deep[0] <= 9.0, "%s: Faust hält das Feuerzeug (%d Kuppen, höchstens %.1f mm eingedrückt)" % [which, touch[0], deep[0]])
		ok(wrist < 12.0, "%s: Handgelenke im Kegel (%.0f° darüber)" % [which, wrist])
		ok(jump < 0.1 and turn < 30.0, "%s: kein Sprung (%.0f mm, %.0f° je Bild)" % [which, jump * 1000.0, turn])
		ok(size1 < size0 * 0.65, "%s: Joint wird kürzer (%.0f auf %.0f mm)" % [which, size0 * 1000.0, size1 * 1000.0])
		ok(lift > 0.12, "%s: Glut bleibt weg von der Kamera (%.2f m)" % [which, lift])
		ok(drags.size() == (plan["drags"] as Array).size() and ends == [true], "%s: %d Züge, sauber zu Ende" % [which, drags.size()])
		_step(5)
		ok(hands.mode == Hands.Mode.REST and not hands.prop_joint.visible and not hands.prop_lighter.visible, "%s: danach sind beide Hände leer" % which)
	for how: String in ["Waffe", "Schlag", "Deckung", "Treffer"]:
		hands.set_weapon("")
		_step(40)
		var over: Array[bool] = []
		var cb := func(full: bool) -> void: over.append(full)
		hands.smoke.ended.connect(cb)
		hands.start_smoke("stand")
		_step(170)
		_fresh()
		match how:
			"Waffe":
				hands.set_weapon("pistol")
			"Schlag":
				hands.punch(1)
			"Deckung":
				blocked = true
			"Treffer":
				hands.stop_smoke()
		_step(20)
		ok(over == [false] and not hands.smoke.active() and not hands.prop_joint.visible and not hands.prop_lighter.visible, "%s bricht ab" % how)
		ok(hands.arms[1].position.is_finite() and jump < 0.16, "%s: Hand springt nicht (%.0f mm je Bild)" % [how, jump * 1000.0])
		blocked = false
		hands.smoke.ended.disconnect(cb)
		_step(40)
	hands.set_weapon("")
	_step(40)


## Abstand von Zeige- und Mittelfinger zum Joint (mm, minus = Haut eingedrückt): Er wird mit den Seiten der Finger gehalten, nicht mit den Kuppen.
func _joint_gaps() -> Array[float]:
	var out: Array[float] = []
	var shapes := hands.grip_shapes("joint", 1)
	for f in 2:
		var pts := HandGrip.chain_at(hands.skeletons[1], 1, f, hands._grip_of("joint", 1))
		var near := INF
		for l in 3:
			for q in 9:
				near = minf(near, HandGrip.nearest(shapes, pts[l].lerp(pts[l + 1], q / 8.0)) - float(HandGrip._radii(f)[l]))
		out.append(near * 1000.0)
	return out
