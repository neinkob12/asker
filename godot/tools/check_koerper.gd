extends SceneTree
## Prüfung „Körper“ (Auftrag 65), ohne die Stadt:  godot --headless --path godot --fixed-fps 60 --script tools/check_koerper.gd
## 1. Anfahren als Tabelle: Tempo × Wagenart × Trefferpunkt, mit Vollbremsung nach dem Treffer. Wurfweite, Höhe, Tempo des Körpers, Lage.
## 2. Liegende und Tote: Stoß bei Schuss, Schlag und Überrollen, kein zweiter Tod, Ruhe kostet nichts, Wecken ohne Ruck.
## `--nur=wurf|liegen`, `--modell=klein,van`, `--tempo=30,50`, `--quer=0,0.7`, `--roll=1` (Wagen fährt mit gleichem Tempo weiter).

const Lab = preload("res://tools/koerper_lab.gd")
var lab
var opts := {}
var n_ok := 0
var n_bad := 0


func ok(c: bool, text: String) -> void:
	if c:
		n_ok += 1
	else:
		n_bad += 1
	print("  ", "OK     " if c else "FEHLER ", text)


func o(k: String, d: String) -> String:
	return String(opts.get(k, d))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame
	lab = Lab.new()
	await lab.setup(self)
	if o("nur", "wurf") == "wurf":
		await _wurf()
	if o("nur", "liegen") == "liegen":
		await _liegen()
	print("%d Prüfungen, %d Fehler" % [n_ok + n_bad, n_bad])
	quit(1 if n_bad > 0 else 0)


func _wurf() -> void:
	print("Anfahren (Weite längs, Hüfte höchstens, Rumpf höchstens im Verhältnis zum Wagen, auf der Haube, Zeit bis er liegt)")
	for m in o("modell", "klein,suv,van").split(","):
		for t in o("tempo", "7,12,30,50").split(","):
			for q in o("quer", "0,0.7").split(","):
				await _fall(m, float(t), float(q))
	if not opts.has("modell"):
		for t: float in [20.0, 40.0]:
			await _bus(t)


func _bus(kmh: float) -> void:
	var v0 := kmh / 3.6
	var p = lab.ped(Vector3.ZERO, PI * 0.5, 9300)
	var b = lab.bus(Vector3(0, 0, 6.5 + v0 * 0.5), v0)
	var hit := -1
	var top := 0.0
	var inside := 0
	for i in 600:
		await physics_frame
		if hit < 0 and p.state != p.State.STAND:
			hit = i
		if hit >= 0:
			var h: Vector3 = Lab.hips(p)
			top = maxf(top, h.y)
			if h.z > b.pos.y - b.hl + 0.15 and h.y > 0.35:
				inside += 1
			if i > hit + 30 and p.state != p.State.RAGDOLL:
				break
	var w := -Lab.hips(p).z
	print("  bus    %3d km/h: Weite %.1f m, Hüfte bis %.2f m, %d Bilder im Bus, Zustand %d" % [int(kmh), w, top, inside, p.state])
	ok(hit >= 0, "Bus %d km/h trifft" % int(kmh))
	ok(top < 1.35, "eine hohe Front stößt um, sie lädt nicht auf (Hüfte %.2f m)" % top)
	ok(inside < 3, "er steckt nicht in der Front (%d Bilder)" % inside)
	ok(w > v0 * 0.25 and w < v0 * v0 * 0.13 + 2.0, "Weite passt zum Tempo (%.1f m)" % w)
	lab.traffic.sim.vehicles.clear()
	b.node.queue_free()
	p.queue_free()
	await physics_frame


func _fall(model: String, kmh: float, off: float) -> void:
	var v0 := kmh / 3.6
	var p = lab.ped(Vector3(off, 0, 0), PI * 0.5, int(o("seed", "9100")) + int(kmh) + int(off * 10))
	var half: float = -(CarProfile.of(model)["box"] as AABB).position.z
	var c = lab.car(model, Vector3(0, 0.05, half + 0.5 + v0 * 0.8), v0)
	var hit := -1
	var top := 0.0
	var fast := 0.0
	var on := 0
	var low := 9.0
	var turn := 0.0
	var i := 0
	while i < 900:
		if hit < 0:
			if p.state != p.State.STAND:
				hit = i
			else:
				Lab.keep(c, v0)
		elif o("roll", "0") == "1":
			Lab.keep(c, v0)
		else:
			c.test_input = Vector2(-1.0 if c.linear_velocity.z < -0.4 else 0.0, 0.0)
		await physics_frame
		i += 1
		if hit >= 0 and p.state == p.State.RAGDOLL:
			var h: Vector3 = Lab.hips(p)
			top = maxf(top, h.y)
			for bn in ["DEF-hips", "DEF-spine.002"]:
				fast = maxf(fast, Ragdoll.body(p.ragdoll, bn).linear_velocity.length())
			turn = maxf(turn, absf(Ragdoll.body(p.ragdoll, "DEF-hips").angular_velocity.y))
			var l: Vector3 = c.global_transform.affine_inverse() * h
			if l.y > 0.75 and absf(l.x) < 1.0 and absf(l.z) < half:
				on += 1
			for bn in ["DEF-head", "DEF-hips", "DEF-foot.L", "DEF-foot.R"]:
				low = minf(low, Lab.bone(p, bn).y)
		if hit >= 0 and i > hit + 30 and p.state in [p.State.DEAD, p.State.KO, p.State.STAND, p.State.GETUP]:
			break
		if (hit < 0 and i > 400) or (kmh < 8.0 and hit >= 0 and i > hit + 90):
			break
	if kmh < 8.0:
		var free: bool = hit >= 0 and str((lab.impact.last_hit as Dictionary).get("stage", "")) == "shove"
		ok(free and p.state != p.State.RAGDOLL and p.state != p.State.KO, "%s %d km/h: er wird nur weggeschoben" % [model, int(kmh)])
		p.queue_free()
		c.queue_free()
		lab.game.current_vehicle = null
		await physics_frame
		return
	var e: Vector3 = Lab.hips(p)
	var stage := str((lab.impact.last_hit as Dictionary).get("stage", "-")) if hit >= 0 else "-"
	var weit := -e.z
	print("  %-6s %3d km/h quer %.1f: %-7s Weite %5.1f m, seitlich %4.1f, Hüfte bis %.2f m, Tempo ×%.2f, Haube %3d Bilder, Drehung %4.1f, tiefster Punkt %.2f, %.1f s, Zustand %d" % [
			model, int(kmh), off, stage, weit, e.x - off, top, fast / v0, on, turn, low, (i - hit) / 60.0, p.state])
	if o("roll", "0") != "1":
		ok(hit >= 0, "getroffen")
		if kmh >= 15.0 and hit >= 0:
			ok(fast <= v0 * 1.12 + 0.6, "der Rumpf ist nie schneller als der Wagen (%.1f bei %.1f m/s)" % [fast, v0])
			ok(top < 1.1 + v0 * v0 * 0.012, "fliegt nicht wie ein Ball hoch (Hüfte %.2f m)" % top)
			ok(low > -0.12, "nichts versinkt im Boden (%.2f)" % low)
			ok(LyingCheck.is_natural(p.ragdoll, p.skeleton) if p.state == p.State.RAGDOLL else absf(Lab.bone(p, "DEF-spine.002").y - Lab.hips(p).y) < 0.3 or p.state in [p.State.GETUP, p.State.STAND], "liegt, sitzt nicht")
			ok(i < 899 and p.state != p.State.RAGDOLL, "kommt zur Ruhe")
		if off == 0.0 and kmh == 30.0:
			ok(weit > 3.5 and weit < 9.0, "Wurfweite bei 30 km/h: 5 bis 8 m, hier %.1f" % weit)
		if off == 0.0 and kmh == 50.0:
			ok(weit > 11.0 and weit < 20.0, "Wurfweite bei 50 km/h: 13 bis 18 m, hier %.1f" % weit)
	p.queue_free()
	c.queue_free()
	lab.game.current_vehicle = null
	for k in 3:
		await physics_frame


func _toter(at: Vector3, seed_value: int):
	var p = lab.ped(at, 0.6, seed_value)
	for i in 20:
		await physics_frame
	p.take_shot(Vector3(0.3, 0, -1).normalized(), 500.0, at + Vector3(0, 1.5, 4), at + Vector3(0, 1.3, 0))
	for i in 420:
		await physics_frame
		if p.state == p.State.DEAD and i > 60 and p.frozen:
			break
	return p


func _liegen() -> void:
	print("Liegende und Tote")
	var EV: Node = root.get_node("Events")
	var ShotC = load("res://scripts/weapons/shot.gd")
	var Defs = load("res://scripts/weapons/weapon_defs.gd")
	var p = await _toter(Vector3.ZERO, 9203)
	ok(p.dead and p.state == p.State.DEAD, "er ist tot und liegt")
	ok(not p.ragdoll.is_simulating_physics(), "in Ruhe rechnet keine Physik")
	EV.clear_history()
	var names := {"DEF-hips": 1, "DEF-spine.002": 2, "DEF-head": 4, "DEF-shin.L": 12, "DEF-forearm.R": 9}
	for bn: String in names:
		var before := {}
		for b2 in names:
			before[b2] = Lab.bone(p, b2)
		var at: Vector3 = before[bn]
		var from := at + Vector3(1.4, 1.5, 0.4)
		var dir := (at - from).normalized()
		var hit: Dictionary = ShotC.cast(root.world_3d.direct_space_state, from, dir, 9.0)
		ok(hit.get("collider") == p, "Schuss auf %s trifft den Liegenden (%s)" % [bn, hit.get("part", "daneben")])
		if hit.get("collider") != p:
			continue
		var part: String = hit["bone"]
		var tip: String = {"DEF-thigh.L": "DEF-shin.L", "DEF-thigh.R": "DEF-shin.R"}.get(part, part)       # der Oberschenkel dreht um die Hüfte: das Knie zählt
		var p0: Vector3 = Lab.bone(p, tip)
		p.wake_body()                              # erst nur wecken: Das darf man nicht sehen
		var jump := 0.0
		for b2 in names:
			jump = maxf(jump, (Lab.bone(p, b2) - (before[b2] as Vector3)).length())
		var res: Dictionary = ShotC.apply(hit, dir, Defs.get_def("pistol"), from, lab.gore)
		ok(not bool(res.get("killed", true)), "  kein zweiter Tod")
		var far := 0.0
		for i in 240:
			await physics_frame
			far = maxf(far, (Lab.bone(p, tip) - p0).length())
			if i > 20 and p.state == p.State.DEAD:
				break
		ok(far > 0.03 and far < 0.8, "  %s bewegt sich spürbar (%.0f cm)" % [part, far * 100.0])
		ok(jump < 0.02, "  der Rest macht beim Wecken keinen Satz (%.1f cm)" % (jump * 100.0))
		ok(p.state == p.State.DEAD and not p.ragdoll.is_simulating_physics(), "  danach ist wieder Ruhe")
	ok(EV.count("crime") == 0, "Schüsse auf einen Toten sind keine neue Tat (%d Meldungen)" % EV.count("crime"))
	var kicked: Vector3 = Lab.hips(p)
	p.take_hit(Vector3(0, 0, -1), 30.0, Lab.hips(p) + Vector3(0, 1, 1))
	var moved := 0.0
	for i in 200:
		await physics_frame
		moved = maxf(moved, (Lab.hips(p) - kicked).length())
		moved = maxf(moved, (Lab.bone(p, "DEF-spine.002") - kicked).length() - 0.35)
	ok(moved > 0.02, "ein Tritt bewegt ihn (%.0f cm)" % (moved * 100.0))
	for kmh: float in [15.0, 40.0]:
		var c0: Vector3 = Lab.hips(p)
		var v0 := kmh / 3.6
		var c = lab.car("klein", Vector3(c0.x + 0.55, 0.05, c0.z + 4.0 + v0 * 0.8), v0)
		var o0: int = lab.impact.stats["overruns"]
		var up := 0.0
		for i in 420:
			if c.global_position.z > c0.z - 4.0:
				Lab.keep(c, v0)
				if c.global_position.z < c0.z + 2.4:
					up = maxf(up, c.linear_velocity.y)
			await physics_frame
			if i > 200 and p.state == p.State.DEAD:
				break
		var slid := Vector2(Lab.hips(p).x - c0.x, Lab.hips(p).z - c0.z)
		ok(int(lab.impact.stats["overruns"]) - o0 == 2, "%d km/h: beide Achsen rollen darüber (%d)" % [int(kmh), int(lab.impact.stats["overruns"]) - o0])
		ok(slid.length() > 0.25 and slid.length() < 6.0, "  er wird mitgezogen (%.2f m)" % slid.length())
		ok(up > 0.12, "  das Auto holpert (%.2f m/s)" % up)
		ok(p.state == p.State.DEAD and p.dead, "  er bleibt tot liegen (Zustand %d)" % p.state)
		ok(Lab.hips(p).y > 0.02 and Lab.hips(p).y < 0.4, "  liegt auf der Straße (Hüfte %.2f m)" % Lab.hips(p).y)
		c.queue_free()
		lab.game.current_vehicle = null
		await physics_frame
	p.queue_free()
