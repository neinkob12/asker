extends SceneTree
## Rettungsdienst und Feuerwehr (Auftrag 66, `docs/rettung.md`). Ohne Stadt außer Teil `stadt`:
##   godot --headless --path godot --fixed-fps 60 --script tools/check_rescue.gd -- --nur=daten|ablauf|feuer|abbruch|enge|weit|stadt|stadtfeuer|stadttot
## Ohne `--nur` laufen alle Teile ohne Stadt (rund 90 s). `--fixed-fps 30` oder `45` misst Griffe und Füße bei anderer Bildrate, `--plan=` nur eine Aufgabe.

const RLab := preload("res://tools/rescue_lab.gd")
const Tasks := preload("res://scripts/rescue/rescue_tasks.gd")
const B := preload("res://scripts/rescue/rescue_balance.gd")
const GRIP_MAX := 0.03                     # m: so weit darf eine Hand vom Griff weg sein, während sie zufasst
const SLIP_MAX := 14.0                     # % des Wegs, um die der aufgesetzte Fuß rutscht
const STAND_SLIP := 0.06                   # m je Sekunde an der Arbeit
const TEMPO := {"patch": 75.0, "transport": 130.0, "revive": 150.0, "cover": 80.0, "collect": 100.0, "hose": 90.0, "extinguisher": 80.0}
const DO := ["go", "move", "hold", "act", "press", "take", "put", "call", "douse", "help"]

var lab
var checks := 0
var bad := 0
var opts := {}
var dt := 1.0 / 60.0
var _runs: Array = []                      # läuft im Takt der Physik, wie im Spiel (auch wenn weniger Bilder gezeichnet werden)
var _cam: Camera3D
var _feet: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var parts: PackedStringArray = String(opts.get("nur", "daten,ablauf,feuer,abbruch,enge,weit")).split(",")
	await process_frame
	dt = 1.0 / Engine.physics_ticks_per_second
	physics_frame.connect(func() -> void:
		if lab != null and not _runs.is_empty():
			lab.tick(dt))
	if parts[0].begins_with("stadt"):
		await _city(parts[0].trim_prefix("stadt"))
	else:
		if parts.has("daten"):
			_data()
		lab = RLab.new()
		await lab.setup(self)
		if parts.has("ablauf"):
			for plan: String in String(opts.get("plan", "patch,transport,revive,cover,collect")).split(","):
				await _run(plan)
		if parts.has("feuer"):
			for plan: String in String(opts.get("plan", "hose,extinguisher")).split(","):
				await _run_fire(plan)
		if parts.has("abbruch"):
			await _aborts()
		if parts.has("weit"):
			await _far()
		if parts.has("enge"):
			await _narrow()
			await _several()
	print("%d Prüfungen, %d Fehler" % [checks, bad])
	quit(1 if bad > 0 else 0)


func ok(good: bool, what: String, more := "") -> void:
	checks += 1
	if not good:
		bad += 1
	print("  %s %s%s" % ["OK    " if good else "FEHLER", what, "" if more == "" else " (" + more + ")"])


# --- Daten: Jede Aufgabe muss sich aus bekannten Plätzen, Griffen, Dingen und Bewegungen zusammensetzen ----------------------------------

func _data() -> void:
	print("-- Aufgaben")
	var lib: AnimationLibrary = load("res://assets/characters/people/rescue.res")
	var used := {}
	for plan: String in Tasks.PLANS:
		var wrong: Array = []
		for ph: String in Tasks.PLANS[plan]:
			used[ph] = true
			if not Tasks.PHASES.has(ph):
				wrong.append("Phase " + ph)
				continue
			for who: String in Tasks.PHASES[ph]:
				for s: Dictionary in Tasks.PHASES[ph][who]:
					wrong.append_array(_step_errors(ph, who, s, lib))
			if not (Tasks.PHASES[ph] as Dictionary).has_all(["a", "b"]):
				wrong.append(ph + " ohne a oder b")
		ok(wrong.is_empty(), "Aufgabe %s ist vollständig" % plan, ", ".join(wrong))
		ok(TEMPO.has(plan), "Aufgabe %s hat hier eine Prüfung" % plan)
	var spare: Array = Tasks.PHASES.keys().filter(func(p: String) -> bool: return not used.has(p))
	ok(spare.is_empty(), "keine Phase ohne Aufgabe", ", ".join(spare))


func _step_errors(ph: String, who: String, s: Dictionary, lib: AnimationLibrary) -> Array:
	var out: Array = []
	var at := "%s/%s/" % [ph, who]
	if not s.get("do", "") in DO:
		out.append(at + str(s.get("do")))
	for k: String in ["at", "follow"]:
		if s.has(k) and not (Tasks.PLACES if s["do"] == "put" else Tasks.SPOTS).has(s[k]):
			out.append(at + "Platz " + str(s[k]))
	for h: String in s.get("hands", {}):
		var g: String = s["hands"][h]
		if not Tasks.GRIPS.has(g) and not (Tasks.GRIPS.has(g + "_l") and Tasks.GRIPS.has(g + "_r")):
			out.append(at + "Griff " + g)
	if s.get("clip", "") != "" and not lib.has_animation(s["clip"]):
		out.append(at + "Bewegung " + s["clip"])
	for c: String in s.get("scrub", {}):
		if not lib.has_animation(c):
			out.append(at + "Bewegung " + c)
	return out


# --- Abläufe --------------------------------------------------------------------------------------------------------------------------------

func _run(plan: String, at := Vector3(4.0, 0, 7.5), yaw := 1.2, secs := 0.0) -> void:
	print("-- ", plan)
	var car: Dictionary = lab.truck("rettungswagen", Vector3.ZERO, 0.0)
	var people: Array = lab.crew("crew_ems", [Vector3(-1.7, 0, -1.4), Vector3(1.7, 0, -1.4)])
	var pat = await lab.fallen(at, yaw, "dead" if plan in ["cover", "collect"] else "hurt", 9107)
	var before := _things()
	var said: Array = []
	var j = lab.start(car, people, plan, pat)
	j.happened.connect(func(w: String, _j) -> void: said.append(w))
	ok(j.plan == plan, "die Aufgabe passt an diesen Ort", j.plan)
	await _through(j, plan, secs)
	var want: Dictionary = {"patch": "revived", "transport": "loaded", "revive": "loaded", "cover": "covered", "collect": "loaded"}
	ok(said.has(want[plan]), "Ergebnis: " + want[plan], str(said))
	if plan == "patch":
		ok(pat.state != pat.State.KO and pat.climber == null, "der Verletzte steht wieder für sich selbst")
	ok(pat.climber == null, "der Verletzte oder Tote gehört wieder sich selbst")
	_after(j, people, before)
	await _clear([car["node"], pat], people)


func _run_fire(plan: String) -> void:
	print("-- ", plan)
	var car: Dictionary = lab.truck("firetruck", Vector3.ZERO, 0.0)
	var people: Array = lab.crew("crew_fire", [Vector3(-1.9, 0, -1.6), Vector3(1.9, 0, -1.6)])
	var fire: Node3D = lab.small_fire(Vector3(3, 0, 10)) if plan == "extinguisher" else lab.small_fire(Vector3(3, 0, 15), 1.0)
	await physics_frame
	var before := _things()
	var j = lab.start(car, people, "hose", null, {"kind": "fire", "fire": fire})
	ok(j.plan == plan, "das passende Gerät für die Größe", j.plan)
	var dist: float = j.flat(j.fire.atk.origin, fire.global_position)
	ok(dist > fire.radius + 1.0, "sie stehen nicht im Feuer", "%.1f m" % dist)
	await _through(j, plan)
	ok(fire.state == "out", "das Feuer ist aus", "%.0f Punkte" % fire.points)
	ok(fire.kinds.keys() == (["powder"] if plan == "extinguisher" else ["water"]), "gelöscht mit dem richtigen Mittel", str(fire.kinds.keys()))
	if plan == "hose":
		ok(j.fire.landed > j.fire.sprayed / 12.0 * 0.7, "der Strahl trifft das Feuer", "%.1f s" % j.fire.landed)
		ok(j.fire.full > 2.0, "ein Schlauch lag auf dem Boden", "%.1f m" % j.fire.full)
	_after(j, people, before)
	await _clear([car["node"], fire], people)


## Einen Einsatz bis zum Ende laufen lassen und dabei Hände und Füße messen
func _through(j, plan: String, secs := 0.0) -> void:
	var most: float = secs if secs > 0.0 else float(TEMPO.get(plan, 120.0))
	var left: Array = []
	_watch(j)
	await physics_frame
	_runs = [j]
	while not j.done and j.time < 300.0:
		await process_frame
		_look(j, root.get_process_delta_time())
		if not j.done and j.phase() == "board":
			left = _litter(j)
	_runs = []
	ok(left.is_empty(), "es bleibt kein Gerät liegen", ", ".join(left))
	ok(j.done and j.aborted == "", "läuft bis zum Abfahren", "%.0f s, %s" % [j.time, j.aborted])
	ok(j.time < most, "nicht zu lang", "%.0f s" % j.time)
	ok(j.misses == 0, "die Schritte gehen auf", "%d Aussetzer %s" % [j.misses, ", ".join(j.missed_steps)])
	ok(j.pushed < 1.0, "niemand geht durch etwas hindurch", "%.1f s" % j.pushed)
	var worst := 0.0
	var where := ""
	for g: String in j.grips:
		if float(j.grips[g]) > worst:
			worst = j.grips[g]
			where = g
	ok(j.grips.size() > 2 and worst < GRIP_MAX, "die Hände greifen wirklich zu", "%d Griffe, größter Rest %.3f m %s" % [j.grips.size(), worst, where])
	for f: Dictionary in _feet:
		var s := 100.0 * float(f["slip"]) / maxf(float(f["way"]), 0.01)
		ok(s < SLIP_MAX, "Füße von %s rutschen beim Gehen nicht" % f["who"], "%.1f %% auf %.0f m" % [s, f["way"]])
		if opts.has("genau"):
			for k: String in f["by"]:
				if f["by"][k][1] > 0.8:
					print("       %s: %.0f %% auf %.1f m" % [k, 100.0 * f["by"][k][0] / f["by"][k][1], f["by"][k][1]])
		var w := float(f["work"]) / maxf(float(f["work_t"]), 0.01)
		ok(w < STAND_SLIP, "Füße von %s stehen bei der Arbeit" % f["who"], "%.3f m/s" % w)
		if opts.has("genau"):
			for k: String in f["at"]:
				if f["at"][k][0] > 0.05:
					print("       %s: %.2f m in %.1f s" % [k, f["at"][k][0], f["at"][k][1]])


func _watch(j) -> void:
	_feet.clear()
	for a in j.crew:
		var probes: Array = []
		for n in ["DEF-toe.L", "DEF-toe.R"]:
			var p := BoneAttachment3D.new()
			p.bone_name = n
			a.ped.skeleton.add_child(p)
			probes.append(p)
		_feet.append({"who": a.role, "actor": a, "probes": probes, "last": [], "slip": 0.0, "way": 0.0, "by": {}, "at": {}, "work": 0.0, "work_t": 0.0, "pos": a.ped.global_position})


## Die Kamera bleibt bei den Leuten: Ab 30 m gilt eine Figur als fern, und wer nicht im Bild ist, wird seltener animiert.
func _follow(j) -> void:
	if not is_instance_valid(j.crew[0].ped):
		return
	if not is_instance_valid(_cam):
		_cam = Camera3D.new()
		root.add_child(_cam)
	_cam.make_current()
	var mid: Vector3 = j.crew[0].ped.global_position
	if is_instance_valid(j.crew[1].ped):
		mid = (mid + j.crew[1].ped.global_position) * 0.5
	_cam.global_position = mid + Vector3(7, 4, 7)
	_cam.look_at(mid)


func _look(j, dt: float) -> void:
	_follow(j)
	for f: Dictionary in _feet:
		var a = f["actor"]
		if j.done or not is_instance_valid(a.ped):
			continue
		var now: Array = (f["probes"] as Array).map(func(p: Node3D) -> Vector3: return p.global_position)
		if (f["last"] as Array).size() == 2:
			# wie `check_steps`: Der ruhigere Ballen am Boden zählt, in der Flugphase beim Laufen rutscht nichts
			var least := INF
			var low := INF
			for k in 2:
				low = minf(low, now[k].y)
				if now[k].y < 0.06:
					least = minf(least, j.flat(now[k], f["last"][k]))
			least = least if low < 0.03 and least < 6.0 * dt else 0.0
			var step: float = j.flat(a.ped.global_position, f["pos"])
			if step > 0.2 * dt:
				var key := "%s %s" % [j.phase(), a.pose.clip if a.pose.weight > 0.5 else a.ped.steps.clip]
				var g: Array = (f["by"] as Dictionary).get_or_add(key, [0.0, 0.0])
				g[0] += least
				g[1] += step
				f["slip"] = float(f["slip"]) + least
				f["way"] = float(f["way"]) + step
			elif step < 0.02 * dt:                                # ganz langsames Nachrücken ist weder Gehen noch Arbeit
				f["work"] = float(f["work"]) + least
				var what := "%s %s" % [j.phase(), a.pose.clip if a.pose.weight > 0.5 else ("steht" if a.ped.steps.clip == "" else a.ped.steps.clip)]
				var h: Array = (f["at"] as Dictionary).get_or_add(what, [0.0, 0.0])
				h[0] += least
				h[1] += dt
				f["work_t"] = float(f["work_t"]) + dt
		f["last"] = now
		f["pos"] = a.ped.global_position


## Liegt beim Abfahren noch Gerät herum? (Strahlrohr, Kegel, Rucksack …)
func _litter(j) -> Array:
	var out: Array = []
	for n: String in j.props:
		var p = j.prop(n)
		if p != null and p.visible and p.global_position.y < 0.5:
			out.append(n)
	return out


func _things() -> int:
	return lab.game.get_child_count()


func _after(j, people: Array, before: int) -> void:
	await_free(j)
	for p in people:
		ok(p.climber == null and not p.has_meta("keep_live") and p.state == p.State.STAND, "die Einsatzkraft ist wieder frei")


func await_free(_j) -> void:
	ok(get_nodes_in_group("road_obstacles").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).is_empty(), "keine Sperrfläche bleibt zurück")


func _clear(nodes: Array, people: Array) -> void:
	lab.jobs.clear()
	for n in nodes + people:
		if is_instance_valid(n):
			n.queue_free()
	for c in lab.game.get_children():
		if c.name.begins_with("Tuch"):
			c.queue_free()
	for k in 3:
		await physics_frame


# --- Abbrüche -----------------------------------------------------------------------------------------------------------------------------

func _aborts() -> void:
	print("-- Abbrüche")
	for why: String in ["wagen", "flucht", "tod", "feuerwagen"]:
		var fire := why == "feuerwagen"
		var car: Dictionary = lab.truck("firetruck" if fire else "rettungswagen", Vector3.ZERO, 0.0)
		var people: Array = lab.crew("crew_fire" if fire else "crew_ems", [Vector3(-1.9, 0, -1.6), Vector3(1.9, 0, -1.6)])
		var pat = null if fire else await lab.fallen(Vector3(4, 0, 7.5), 1.2, "hurt", 9107)
		var blaze: Node3D = lab.small_fire(Vector3(3, 0, 15), 1.0) if fire else null
		var j = lab.start(car, people, "hose" if fire else "transport", pat, {"kind": "fire", "fire": blaze} if fire else {})
		var at := {"wagen": "push_back", "flucht": "bandage", "tod": "examine", "feuerwagen": "attack"}
		while not j.done and j.time < 100.0 and not (j.phase() == at[why] and j.time - float(j.history[-1][1]) > 3.0):
			lab.tick(dt)
			await physics_frame
		ok(not j.done, "%s: der Einsatz läuft in %s" % [why, at[why]])
		match why:
			"wagen", "feuerwagen":
				(car["node"] as Node).queue_free()              # der Spieler fährt mit dem Wagen weg
				j.abort("wagen")
			"flucht":
				people[0]._begin_flee()
			"tod":
				pat.die(Vector3.FORWARD)
		for k in 20:
			lab.tick(dt)
			await physics_frame
		if why == "tod":
			ok(not j.done and j.plan == "cover", "stirbt er unterwegs, decken sie ihn zu", j.plan)
			while not j.done and j.time < 150.0:
				lab.tick(dt)
				await physics_frame
			ok(j.aborted == "" and pat.dead, "und fahren danach ab", j.aborted)
		else:
			ok(j.done and j.aborted != "", "%s: sauber abgebrochen" % why, j.aborted)
			for p in people:
				ok(p.climber == null, "%s: die Einsatzkraft ist frei" % why)
				var pose = p.skeleton.get_node("RescuePose")
				ok(pose.carry.is_empty(), "%s: nichts klebt an der Hand" % why)
			if pat != null:
				ok(pat.climber == null and pat.global_position.y < 0.3, "%s: der Verletzte liegt auf dem Boden, nicht in der Luft" % why, "%.2f m" % pat.global_position.y)
		await _clear([car["node"], pat, blaze], people)


# --- Platz und mehrere Opfer ----------------------------------------------------------------------------------------------------------------

func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	(c.shape as BoxShape3D).size = size
	b.add_child(c)
	lab.game.add_child(b)
	b.global_position = at
	return b


func _narrow() -> void:
	print("-- enge Straße")
	for c: Array in [[2.6, 7.5], [1.5, 7.5], [1.5, -6.5]]:
		var wide: float = c[0]
		# Häuser oder Parker auf beiden Seiten, der Verletzte liegt vor dem Wagen
		var walls: Array = [_wall(Vector3(-wide, 1, 0), Vector3(0.4, 2, 40)), _wall(Vector3(wide, 1, 0), Vector3(0.4, 2, 40))]
		var car: Dictionary = lab.truck("rettungswagen", Vector3.ZERO, 0.0)
		var people: Array = lab.crew("crew_ems", [Vector3(-1.2, 0, 4.5), Vector3(1.2, 0, 4.5)])
		var pat = await lab.fallen(Vector3(0.2, 0, c[1]), 0.1, "hurt", 9107)
		await physics_frame
		var j = lab.start(car, people, "transport", pat)
		var plan: String = j.plan
		while not j.done and j.time < 200.0:
			lab.tick(dt)
			await physics_frame
		if wide < 2.0:
			ok(j.aborted == "platz" and j.time < 1.0, "%.1f m Platz: Weder Türen noch Leute kommen vorbei, der kurze Ablauf übernimmt" % (wide * 2.0 - 0.4), j.aborted)
			await _clear([car["node"], pat] + walls, people)
			continue
		ok(j.done and j.time < 130.0 and j.aborted == "" and j.pushed < 2.0, "%.1f m Platz, Verletzter dahinter: %s geht zu Ende" % [wide * 2.0 - 0.4, plan], "%.0f s, Abbruch '%s'" % [j.time, j.aborted])
		for a in j.crew:
			for l in a.record:
				if l[1] > 5.0:
					print("       lang: ", a.role, " ", l[0], " %.1f" % l[1], " Versuche geschoben %.1f" % j.pushed)
		await _clear([car["node"], pat] + walls, people)


func _several() -> void:
	print("-- zwei Opfer, zwei Wagen")
	var cars: Array = []
	var people: Array = []
	var pats: Array = []
	var list: Array = []
	for k in 2:
		var car: Dictionary = lab.truck("rettungswagen", Vector3(k * 9.0, 0, 0), 0.0)
		var team: Array = lab.crew("crew_ems", [Vector3(k * 9.0 - 1.7, 0, -1.4), Vector3(k * 9.0 + 1.7, 0, -1.4)])
		var pat = await lab.fallen(Vector3(3.0 + k * 3.0, 0, 8.0), 0.4 + k, "hurt", 9107 + k)
		cars.append(car["node"])
		people.append_array(team)
		pats.append(pat)
		list.append(lab.start(car, team, "transport", pat))
	var i := 0
	while i < 200.0 / dt and not (list[0].done and list[1].done):
		lab.tick(dt)
		await physics_frame
		i += 1
	for k in 2:
		ok(list[k].done and list[k].aborted == "", "Opfer %d wird abgefahren" % (k + 1), "%.0f s, Abbruch '%s'" % [list[k].time, list[k].aborted])
	await _clear(cars + pats, people)


## Am großen Platz hält der Wagen oft 50 m entfernt: Trage und Schlauch reichen trotzdem hin, und nichts springt, weil eine Frist abläuft.
func _far() -> void:
	await _run("transport", Vector3(6, 0, 52), 1.2, 215.0)
	print("-- Schlauch über 50 m")
	var car: Dictionary = lab.truck("firetruck", Vector3.ZERO, 0.0)
	var people: Array = lab.crew("crew_fire", [Vector3(-1.9, 0, -1.6), Vector3(1.9, 0, -1.6)])
	var fire: Node3D = lab.small_fire(Vector3(3, 0, 58), 1.0)
	await physics_frame
	var j = lab.start(car, people, "hose", null, {"kind": "fire", "fire": fire})
	await _through(j, "hose", 170.0)
	ok(fire.state == "out" and j.fire.full > 35.0, "der Schlauch reicht hin und löscht", "%.0f m" % j.fire.full)
	await _clear([car["node"], fire], people)


## Warum hängt es? Leute, Ziele, Berührungen und Fahrzeuge im Raum des Wagens (vorn = −z)
func _where(j, sim) -> void:
	var inv: Transform3D = (j.car_xf.call() as Transform3D).affine_inverse()
	print("       ", j.missed_steps[-1])
	for a in j.crew:
		var ped = a.ped
		print("         %s bei %.1v, Ziel %.1v, hing %.1f s an %s" % [a.role, inv * ped.global_position, inv * (a.goal.get("at", Vector3.ZERO) as Vector3), a._shoved, a.blocker])
		for h in ped.get_slide_collision_count():
			var c = ped.get_slide_collision(h)
			if c.get_normal().y < 0.7:
				print("           stößt an ", c.get_collider(), " bei %.1v" % (inv * c.get_position()))
	for o in sim.vehicles:
		var q: Vector3 = inv * Vector3(o.pos.x, 0, o.pos.y)
		if absf(q.x) < 5.0 and absf(q.z) < 12.0 and q.length() > 1.0:
			print("         Verkehr: %s %.1v" % [o.model, q])


# --- Im echten Spiel ------------------------------------------------------------------------------------------------------------------------

func _city(what: String) -> void:
	var fire := what == "feuer"
	var dead := what == "tot"
	print("-- in der Stadt: ", {"": "Rettungsdienst", "feuer": "Feuerwehr", "tot": "Toter wird zugedeckt und abgeholt"}[what])
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://check_rescue_save.json"
	gs.autosave_enabled = false
	gs.delete_save()
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"systems": "traffic,crime,wanted,carfire,figures,shops,obstacles", "nocustomers": "1", "hour": "8.5"}
	root.add_child(main)
	var n := 0
	while not main.game_ready and n < 900:
		await physics_frame
		n += 1
	var tr = main.systems.get("traffic")
	var w = main.systems.get("wanted")
	ok(w != null and tr != null, "Spiel ist bereit")
	# Ort: am Gehweg, gut zehn Meter von der Stelle, an der ein Wagen für den Startplatz hielte
	var pp: Vector3 = main.player.global_position
	if opts.has("ort"):                                        # irgendwo in der Stadt, mit dem Spieler daneben
		var rng := RandomNumberGenerator.new()
		rng.seed = 660 + int(opts["ort"])
		var spots: Array = get_nodes_in_group("pedestrians").filter(func(p: Node3D) -> bool: return p.role == "civil" and absf(p.global_position.y) < 0.4)
		pp = (spots[rng.randi() % spots.size()] as Node3D).global_position
		main.player.global_position = pp + Vector3(0, 0.2, 0)
		for k in 90:
			await physics_frame
		print("  Ort %.0v" % pp)
	var lane: Array = tr.sim.pursuit.place_near(Vector2(pp.x, pp.z))
	var road: Vector2 = tr.sim.net.pos_at(lane[0], lane[1])
	var here := Vector3(road.x, 0, road.y)
	here = load("res://scripts/nav_points.gd").closest(main.player.get_world_3d().navigation_map, here + (pp - here).limit_length(13.0))
	var target: Node3D = null
	if fire:
		if opts.has("auto"):                                    # ein richtiges Auto brennt (und kann hochgehen), sonst ein stehendes Wrack
			target = main.spawn_vehicle("kombi", Color(0.3, 0.3, 0.35), Transform3D(Basis.IDENTITY, here + Vector3(0, 0.4, 0)))
			await physics_frame
			target.ignite(true)
			for k in 20:
				await physics_frame
		else:
			target = RLab.Wreck.new()
			main.add_child(target)
			target.global_position = here
			root.get_node("Events").send("vehicle_burning", {"vehicle": target})
		ok(w.incidents.any(func(i: Dictionary) -> bool: return i["target"] == target), "das Feuer ist gemeldet")
		for inc in w.incidents:
			inc["delay"] = 0.0
	else:
		var next = null                                        # wer am nächsten ist, steht jetzt hier und fällt um
		for p in get_nodes_in_group("pedestrians"):
			if p.role == "civil" and not p.dead and not p.is_protected() and (next == null or p.global_position.distance_to(here) < next.global_position.distance_to(here)):
				next = p
		next.global_position = here + Vector3(0, 0.05, 0)
		await physics_frame
		var ped = w.spawn_injured_near(here)
		ped.wound_count = 3
		if dead:
			ped.die(Vector3.FORWARD)
		w.report_injured(ped, 0.0)
		target = ped
	var at := Vector2(target.global_position.x, target.global_position.z)
	var j = null
	var step := 0
	var shown := 0
	var told := ""
	var phases: Array = []
	while step < 14000:
		# Der Wagen kommt im Zeitraffer, der Einsatz selbst läuft in echter Schrittweite
		if j == null or j.done:
			for k in 10:
				tr.sim.step(1.0 / 25.0)
			tr.call("_handle_events")
			tr.call("_sync_bodies")
		await physics_frame
		step += 1
		for inc in w.incidents.duplicate():                          # Unfälle anderer Leute gehören nicht hierher
			if inc["target"] != target and String(inc["state"]) == "wait":
				w.incidents.erase(inc)
		for u in w.units:
			if u.has("job") and u["job"] != j and u["state"] == "job" and u["incident"]["target"] == target:
				if j != null:
					ok(j.aborted == "" and j.plan == "cover", "zuerst wird er zugedeckt", j.plan + " " + j.aborted)
				j = u["job"]
		if j != null and j.done and w.units.is_empty() and (not dead or j.plan == "collect"):
			break
		if opts.has("genau"):
			var now := ""
			for inc in w.incidents:
				now += " [%s %s%s%s]" % [inc["state"], "" if inc["target"] == target else "fremd ", "Tuch " if inc.has("blanket") else "", "abholen" if inc.has("collect") else ""]
			for u in w.units:
				now += " (%s %s)" % [u["state"], u["job"].plan if u.has("job") else ""]
			if now != told:
				told = now
				print("       %d:%s" % [step, now])
		if opts.has("genau") and j != null and j.misses > shown:
			shown = j.misses
			_where(j, tr.sim)
		if step % 1500 == 0:
			for u in w.units:
				print("       %d: %s, noch %.0f m, Schritt %s" % [step, u["state"], at.distance_to(u["veh"].pos), j.phase() if j != null else "-"])
	ok(j != null, "der Einsatz wird ausgespielt", str(w.stats))
	if j == null:
		return
	phases = j.history.map(func(h: Array) -> String: return h[0])
	ok(j.aborted == "", "läuft bis zum Abfahren", "%s nach %.0f s in %s, %s" % [j.plan, j.time, phases[-1] if not phases.is_empty() else "-", j.aborted])
	ok(j.misses <= 3, "die Schritte gehen auf", "%d Aussetzer, %.1f s geschoben %s" % [j.misses, j.pushed, ", ".join(j.missed_steps)])
	for a in j.crew:
		if a.blocker != "":
			print("       %s hing an %s" % [a.role, a.blocker])
	ok(w.units.is_empty(), "der Wagen ist abgefahren", "%d Bilder" % step)
	var left := get_nodes_in_group("pedestrians").filter(func(p: Node) -> bool: return p.has_meta("crew"))
	ok(left.is_empty(), "keine Einsatzkraft bleibt zurück")
	if fire:
		ok((not is_instance_valid(target) or not target.burning) and get_nodes_in_group("fires").all(func(f: Node) -> bool: return f.get("owner_node") != target or f.get("state") == "out") and int(w.stats["fires_out"]) == 1, "das Feuer ist aus", "brennt %s, gelöscht %s, Feuer %s" % [target.burning if is_instance_valid(target) else "-", w.stats["fires_out"], get_nodes_in_group("fires").map(func(f: Node) -> String: return "%s %s" % [f.get("state"), f.get("owner_node") == target])])
	elif dead:
		ok(j.plan == "collect" and int(w.stats["removed"]) == 1, "ein zweiter Wagen holt ihn ab", str(w.stats))
	else:
		ok(int(w.stats.get("transported", 0)) + int(w.stats["revived"]) == 1, "der Verletzte ist versorgt", str(w.stats))
