class_name AlltagDoings
extends Node
## Gründe, unterwegs zu sein (Auftrag 69 H): kleine Handlungen aus `DoingsData` nach und nach an Leuten in deiner Nähe.
## Eine laufende Handlung gehört einer Figur; schießt jemand, rempelt jemand oder übernimmt ein anderes System sie, bricht sie ab.

const B := preload("res://scripts/alltag/alltag_balance.gd")
const D := preload("res://scripts/alltag/doings_data.gd")
const S := Pedestrian.State

var sys: AlltagSystem
var active: Array = []                   # {ped, id, key, steps, i, t, len, target, mate, prop, walk, kneel}
var seen := {}                           # Handlung -> wie oft (Prüfung)
var _next := 3.0
var _spots := {}                         # "ticket", "mailbox", "column", "litter" -> [Vector3]
var _windows: Array = []                 # [Platz davor, Blick zum Fenster]
var _gate := Vector3.INF
var _trams := {}                         # Gleis -> {pos, t}
var _bus := {}
var _on := {}


func setup(s: AlltagSystem) -> void:
	sys = s
	var world: Variant = sys.game.get("world")
	if world != null:
		_find_places(world.placement)
	_on = {"tram_arrived": _on_arrived, "tram_departed": _on_departed}
	for ev: String in _on:
		Events.on(ev, _on[ev])


func _exit_tree() -> void:
	for ev: String in _on:
		Events.off(ev, _on[ev])


func _find_places(pl: Dictionary) -> void:
	var g: Dictionary = pl.get("gate", {})
	if not g.is_empty():
		_gate = Vector3(float(g["x"]), 0.0, -float(g["y"]))
	for p: Dictionary in pl.get("props", []):
		var m := String(p["model"])
		var key := "litter" if m.begins_with("litter") else m
		if key in ["ticket", "mailbox", "column", "litter"]:
			var at := Vector3(float(p["x"]), 0.0, -float(p["y"]))
			var front := Basis(Vector3.UP, float(p.get("yaw", 0.0)) + PI * 0.5) * Vector3.BACK
			if not _spots.has(key):
				_spots[key] = []
			(_spots[key] as Array).append([at, front])
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json"))
	if data is Dictionary:
		for s: Dictionary in data["shops"]:
			var f := Vector3(float(s["facing"][0]), 0, -float(s["facing"][1])).normalized()
			var d := Vector3(float(s["door"][0]), 0, -float(s["door"][1]))
			_windows.append([d + f * 1.25 + f.cross(Vector3.UP) * 1.7, d + f.cross(Vector3.UP) * 1.7])


func busy(ped: Pedestrian) -> bool:
	for a: Dictionary in active:
		if a["id"] == ped.get_instance_id():
			return true
	return false


# ------------------------------------------------------------------------------------------------ Aussuchen

func tick(delta: float) -> void:
	for a: Dictionary in active.duplicate():
		_run(a, delta)
	_next -= delta
	if _next > 0.0:
		return
	_next = sys.rng.randf_range(B.DO_EVERY[0], B.DO_EVERY[1])
	if active.size() < B.DO_MAX and not sys.indoors():
		_pick()


func _pick() -> void:
	var pool: Array = []
	for e: Array in sys.near(sys.player_pos(), B.DO_RANGE[1]):
		if float(e[0]) > B.DO_RANGE[0] and not busy(e[1]) and sys.is_free(e[1]):
			pool.append(e)
	if pool.is_empty():
		return
	for i in mini(3, pool.size()):                          # bis zu drei Versuche, am liebsten jemand im Bild
		var ped: Pedestrian = pool[int(sys.rng.randf() * sys.rng.randf() * pool.size())][1]
		if not sys.in_view(ped.global_position + Vector3(0, 1, 0)) and i < 2:
			continue
		if _choose(ped, pool):
			return


func _choose(ped: Pedestrian, pool: Array) -> bool:
	var carry: AlltagCarry = sys.part("carry")
	var kinds: Array = carry.items_of(ped).map(func(it: Dictionary) -> String: return it["kind"]) if carry != null else []
	var list: Array = []
	var sum := 0.0
	for key: String in D.DOINGS:
		var d: Dictionary = D.DOINGS[key]
		if float(d["w"]) > 0.0 and _fits(ped, d, kinds):
			sum += float(d["w"]) / (1.0 + float(seen.get(key, 0)))        # was man oft gesehen hat, kommt seltener
			list.append([key, sum])
	var x := sys.rng.randf() * sum
	for e: Array in list:
		if x < float(e[1]):
			return start(ped, e[0], pool)
	return false


func _fits(ped: Pedestrian, d: Dictionary, kinds: Array) -> bool:
	var h := sys.hour()
	if d.has("hours") and (h < float(d["hours"][0]) or h > float(d["hours"][1])):
		return false
	if d.has("wet") and (sys.rain() > 0.12) != (int(d["wet"]) == 1):
		return false
	if d.has("needs"):
		return kinds.any(func(k: String) -> bool: return k in (d["needs"] as Array)) and not (ped.phone_mode and String(ped.layers.arm_want["main"]) == "")
	if d.has("needs_not") and kinds.any(func(k: String) -> bool: return k in (d["needs_not"] as Array)):
		return false
	if not d.has("walk"):
		if ped.walk_call or ped.phone_mode or String(ped.layers.arm_want["main"]) == "umbrella" and not d.has("wet"):
			return false
		if kinds.any(func(k: String) -> bool: return (CarryData.KINDS[k] as Dictionary)["hand"] in ["both", "main"]):
			return false
	return not d.has("near") or not _target(ped, d["near"]).is_empty()


## Ziel in der Nähe: [Platz zum Stehen, Punkt zum Ansehen] oder []
func _target(ped: Pedestrian, what: String) -> Array:
	var p := ped.global_position
	match what:
		"gate":
			var d := Vector2(p.x - _gate.x, p.z - _gate.z).length()
			return [p, _gate + Vector3(0, 6, 0)] if d > 13.0 and d < 60.0 else []
		"window":
			for w: Array in _windows:
				if Vector2(p.x - w[0].x, p.z - w[0].z).length() < 7.0:
					return [Vector3(w[0].x, p.y, w[0].z), Vector3(w[1].x, p.y, w[1].z)]
		_:
			var key := "litter" if what == "bin" else what
			for e: Array in _spots.get(key, []):
				var at: Vector3 = e[0]
				if Vector2(p.x - at.x, p.z - at.z).length() < (9.0 if what != "bin" else 14.0):
					var to: Vector3 = (e[1] as Vector3) if what in ["ticket", "mailbox"] else (Vector3(p.x - at.x, 0, p.z - at.z).normalized())
					return [Vector3(at.x, p.y, at.z) + to * (0.62 if what != "column" else 1.5), Vector3(at.x, p.y + 1.2, at.z)]
	return []


# ------------------------------------------------------------------------------------------------ Ablauf

## Eine Handlung beginnen. `pool` = Leute, aus denen eine zweite Person kommt; `target` = fester Zielpunkt [Platz, Blick]
func start(ped: Pedestrian, key: String, pool: Array = [], target: Array = []) -> bool:
	var d: Dictionary = D.DOINGS[key]
	if ped.skeleton == null or busy(ped):
		return false
	if target.is_empty() and d.has("near"):
		target = _target(ped, d["near"])
		if target.is_empty():
			return false
	var mate: Pedestrian = null
	if d.has("two"):
		var far: Array = d.get("far", [0.8, 9.0])
		for e: Array in pool:
			var o: Pedestrian = e[1]
			var dist := o.global_position.distance_to(ped.global_position)
			if o != ped and dist > float(far[0]) and dist < float(far[1]) and not busy(o) and sys.is_free(o) and not o.walk_call and _hands_ok(o):
				mate = o
				break
		if mate == null:
			return false
	seen[key] = int(seen.get(key, 0)) + 1
	var a := {"ped": ped, "id": ped.get_instance_id(), "key": key, "steps": d["steps"], "i": -1, "t": 0.0, "len": 0.0, "target": target, "mate": 0, "walk": d.has("walk"), "prop": {}, "pose": null}
	if not d.has("walk"):
		sys.take(ped, key)
	active.append(a)
	if mate != null:
		var b := a.duplicate()
		b["ped"] = mate
		b["id"] = mate.get_instance_id()
		b["steps"] = d["mate"]
		b["prop"] = {}
		a["mate"] = b["id"]
		b["mate"] = a["id"]
		sys.take(mate, key)
		active.append(b)
		if float(d["gap"]) > 0.0:                            # zueinander gehen: beide treffen sich in der Mitte
			var pa := ped.global_position
			var pb := mate.global_position
			var dir := Vector3(pb.x - pa.x, 0, pb.z - pa.z).normalized()
			var mid := (pa + pb) * 0.5
			a["meet"] = mid - dir * float(d["gap"]) * 0.5
			b["meet"] = mid + dir * float(d["gap"]) * 0.5
			ped.walk_path(PackedVector3Array([a["meet"]]), 1.35)
			mate.walk_path(PackedVector3Array([b["meet"]]), 1.35)
	elif d.has("go"):
		a["meet"] = target[0]
		ped.go_to(target[0], 1.3)
	return true


func _hands_ok(o: Pedestrian) -> bool:
	var carry: AlltagCarry = sys.part("carry")
	return carry == null or carry.items_of(o).all(func(it: Dictionary) -> bool: return not it["side"] in ["both"] and it["hold"] != "stick")


func _mate_of(a: Dictionary) -> Dictionary:
	for b: Dictionary in active:
		if b["id"] == a["mate"]:
			return b
	return {}


func _run(a: Dictionary, delta: float) -> void:
	var v: Variant = a["ped"]
	if not sys.alive(v):
		_end(a, false)
		return
	var ped := v as Pedestrian
	if a["pose"] != null and is_instance_valid(a["pose"]):
		(a["pose"] as RescuePose).time += delta
	a["t"] = float(a["t"]) + delta
	if a["walk"]:
		if not ped.state in [S.WANDER, S.PAUSE, S.STAND, S.ORDER]:
			_end(a, false)
			return
	else:
		if not ped.state in [S.STAND, S.ORDER] or String(ped.get_meta("alltag", "")) != String(a["key"]):
			_end(a, false)
			return
		if int(a["mate"]) != 0 and _mate_of(a).is_empty() and int(a["i"]) < 2:      # die andere Person ist weg
			_end(a, true)
			return
	if a.has("meet"):                                          # noch auf dem Weg zum Treffpunkt
		var there: bool = ped.state == S.STAND
		if there and int(a["mate"]) != 0:
			sys.hold_still(ped)
			_face(a, "mate")
			var m := _mate_of(a)
			there = not m.is_empty() and (m["ped"] as Pedestrian).state == S.STAND
		if not there:
			if float(a["t"]) > 14.0:
				_end(a, true)
			return
		a.erase("meet")
		sys.hold_still(ped)
		var want := float((D.DOINGS[a["key"]] as Dictionary).get("gap", 0.0))
		var tgt: Array = a["target"]
		if want > 0.0 and int(a["mate"]) != 0:
			var other: Pedestrian = _mate_of(a)["ped"]
			var off := absf(other.global_position.distance_to(ped.global_position) - want)
			if off > maxf(1.1, want * 0.5):
				_end(a, true)
				return
			a["slide"] = off * 0.5 * signf(other.global_position.distance_to(ped.global_position) - want)      # die letzten Zentimeter
		elif not tgt.is_empty() and Vector2(ped.global_position.x - tgt[0].x, ped.global_position.z - tgt[0].z).length() > 1.3:
			_end(a, true)                                      # kam nicht hin (etwas stand im Weg)
			return
		a["t"] = 99.0
		a["len"] = 0.0
	if a.has("going"):
		if ped.state != S.ORDER:
			a["len"] = 0.0
			sys.hold_still(ped)
			a.erase("going")
	elif not a["walk"] and ped.state == S.STAND and ped.act != "alltag":
		sys.hold_still(ped)
	if a.has("slide") and int(a["mate"]) != 0:
		var m := _mate_of(a)
		var left := float(a["slide"])
		var go := move_toward(0.0, left, delta * 0.55)
		if m.is_empty() or absf(left) < 0.01:
			a.erase("slide")
		else:
			var to := (m["ped"] as Pedestrian).global_position - ped.global_position
			ped.global_position += Vector3(to.x, 0, to.z).normalized() * go
			a["slide"] = left - go
			if int(a["i"]) == 0:
				a["t"] = minf(float(a["t"]), float(a["len"]) - 0.05)        # erst umarmen, wenn man voreinander steht
	if a.has("beat"):
		var ap := sys.poser(ped)
		ap.nod = float(a["nod0"]) + 0.075 * sin(float(a["t"]) * TAU * float(a["beat"]))
	if a.has("tie"):
		_tie(a, ped)
	if float(a["t"]) >= float(a["len"]) or int(a["i"]) < 0:
		_step(a, ped)


func _step(a: Dictionary, ped: Pedestrian) -> void:
	a["i"] = int(a["i"]) + 1
	a["t"] = 0.0
	for k in ["beat", "tie", "going"]:
		a.erase(k)
	var steps: Array = a["steps"]
	if int(a["i"]) >= steps.size():
		_end(a, true)
		return
	var s: Dictionary = steps[a["i"]]
	var t: Variant = s["t"]
	a["len"] = sys.rng.randf_range(t[0], t[1]) if t is Array else float(t)
	var ap := sys.poser(ped)
	ap.rate = float(s.get("rate", 5.0))
	ap.bend = float(s.get("bend", 0.0))
	ap.nod = float(s.get("nod", 0.0))
	ap.turn = float(s.get("turn", 0.0))
	ap.squat = float(s.get("squat", 0.0))
	ap.set_arm("main", String(s.get("main", "")))
	ap.set_arm("off", String(s.get("off", "")))
	if s.has("item"):
		for it: Dictionary in ap.items:
			if it["side"] in ["L", "R"] and it["hold"] == "level":
				ap.act_arms[it["side"]] = s["item"]
	if s.has("beat"):
		a["beat"] = s["beat"]
		a["nod0"] = ap.nod
	if s.has("prop"):
		_prop(a, ap, s["prop"])
	elif not (a["prop"] as Dictionary).is_empty() and not s.has("main"):
		_unprop(a, ap)
	if s.has("face"):
		_face(a, s["face"])
	if s.has("clip"):
		_clip(a, ped, ap, s)
	elif a["pose"] != null and is_instance_valid(a["pose"]):
		_clip_end(a, ap)
	if s.has("sound"):
		var key: String = s["sound"]
		if key in ["niesen", "lachen"]:
			key += "_" + String(ped.look.get("sex", "m"))
		sys.sound(key, ped.global_position + Vector3(0, 1.5, 0), 0.0 if key.begins_with("niesen") else -4.0)
	if s.has("say"):
		sys.say(ped, s["say"])
	if s.has("run"):
		call(s["run"], a, ped)
	if s.has("go"):
		var dir := Basis(Vector3.UP, ped.look_yaw) * Vector3.BACK
		var to: Vector3 = ped.global_position + dir * (-9.0 if s["go"] == "zurueck" else 9.0)
		if s["go"] == "ziel":
			to = (a["target"] as Array)[0]
		ped.go_to(NavPoints.closest(sys.map(), to), float(s["speed"]))
		a["going"] = true


func _face(a: Dictionary, what: String) -> void:
	var ped: Pedestrian = a["ped"]
	var to := ped.global_position
	if what == "mate":
		var m := _mate_of(a)
		if m.is_empty():
			return
		to = (m["ped"] as Pedestrian).global_position
	elif not (a["target"] as Array).is_empty():
		to = (a["target"] as Array)[1]
	var d := to - ped.global_position
	if Vector2(d.x, d.z).length() > 0.05:
		ped.stand_yaw = atan2(d.x, d.z)


func _prop(a: Dictionary, ap: AlltagPose, model: String) -> void:
	_unprop(a, ap)
	a["prop"] = hold_prop(a["ped"], model)


## Ein Ding für kurze Zeit in die Haupthand (gehört dem Aufrufer: `drop_prop`)
func hold_prop(ped: Pedestrian, model: String, which := "main", tint := Color(0, 0, 0, 0)) -> Dictionary:
	var ap := sys.poser(ped)
	var node := AlltagModels.make(model, tint, 24.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ped.skeleton.add_child(node)
	var mid := AlltagModels.box(model).get_center()
	var it := {"node": node, "kind": "", "model": model, "hold": "hang" if model in ["schluesselbund", "hundebeutel"] else "level", "pose": "", "side": ap.side_of(which), "off": -mid, "yaw": 0.0}
	if model.begins_with("handy"):
		it["turn"] = Basis(Vector3.RIGHT, -0.1) * Basis(Vector3.UP, PI)          # Bildschirm zum Gesicht
		it["off"] = Vector3(0, 0.03, 0)
	ap.items.append(it)
	return it


func drop_prop(ped: Variant, it: Dictionary) -> void:
	if it.is_empty():
		return
	if is_instance_valid(ped):
		var ap := sys.poser(ped, false)
		if ap != null:
			ap.items.erase(it)
	if is_instance_valid(it["node"]):
		(it["node"] as Node).queue_free()


func _unprop(a: Dictionary, _ap: AlltagPose) -> void:
	drop_prop(a["ped"], a["prop"])
	a["prop"] = {}


## Knien: Aufnahme aus der Rettungsbibliothek, die Arme führt dann `RescuePose`
func _clip(a: Dictionary, ped: Pedestrian, ap: AlltagPose, s: Dictionary) -> void:
	var rp: RescuePose = a["pose"] if a["pose"] != null else null
	if rp == null:
		rp = ped.skeleton.get_node_or_null("RescuePose") as RescuePose
		if rp == null:
			rp = RescuePose.new()
			rp.name = "RescuePose"
			rp.ped = ped
			ped.skeleton.add_child(rp)
			ped.skeleton.move_child(ap, -1)
			if ped.foot_lock != null:
				ped.skeleton.move_child(ped.foot_lock, -1)
		a["pose"] = rp
	ap.paused = true
	rp.play(s["clip"], s.has("loop"), 0.0 if s.has("loop") else float(a["len"]))
	rp.free_hand("L")
	rp.free_hand("R")
	if s.has("tie"):
		a["tie"] = true


func _clip_end(a: Dictionary, ap: AlltagPose) -> void:
	var rp: RescuePose = a["pose"]
	rp.free_hand("L")
	rp.free_hand("R")
	rp.play("", false)
	ap.paused = false


## Beide Hände am vorderen Schuh, die Schleife geht in kleinen Zügen auf und zu
func _tie(a: Dictionary, ped: Pedestrian) -> void:
	var sk := ped.skeleton
	var rp: RescuePose = a["pose"]
	var best := Vector3.ZERO
	var far := -1.0e9
	var fwd := Basis(Vector3.UP, ped.look_yaw) * Vector3.BACK
	for s: String in ["L", "R"]:
		var p := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("DEF-foot." + s)).origin
		if (p - ped.global_position).dot(fwd) > far:
			far = (p - ped.global_position).dot(fwd)
			best = p
	var side := fwd.cross(Vector3.UP)
	var t: float = a["t"]
	var pull := 0.035 + 0.05 * maxf(sin(t * 3.4), 0.0)
	for s: String in ["L", "R"]:
		var sg := -1.0 if s == "L" else 1.0
		rp.hold(s, "schuh", best + fwd * 0.07 + Vector3(0, 0.10 + 0.03 * sin(t * 3.4 + 0.6), 0) + side * sg * pull, (Vector3.DOWN - side * sg).normalized(), fwd + Vector3.DOWN, 0.9)


func _end(a: Dictionary, ok: bool) -> void:
	active.erase(a)
	var v: Variant = a["ped"]
	if not is_instance_valid(v):
		return
	var ped := v as Pedestrian
	drop_prop(ped, a["prop"])
	var ap := sys.poser(ped, false)
	if ap != null:
		ap.rest()
		ap.paused = false
	if a["pose"] != null and is_instance_valid(a["pose"]):
		(a["pose"] as Node).queue_free()
	if not a["walk"] and String(ped.get_meta("alltag", "")) == String(a["key"]):
		sys.let_go(ped)
	if ok and a.has("then"):
		(a["then"] as Callable).call()


func stop(ped: Pedestrian) -> void:
	for a: Dictionary in active.duplicate():
		if a["id"] == ped.get_instance_id():
			_end(a, false)


func clear() -> void:
	for a: Dictionary in active.duplicate():
		_end(a, false)


# ------------------------------------------------------------------------------------------------ Was in einem Schritt passiert

## Wer daneben steht, sagt „Gesundheit!“
func bless(_a: Dictionary, ped: Pedestrian) -> void:
	for e: Array in sys.near(ped.global_position, 4.5):
		if e[1] != ped and sys.is_free(e[1]):
			var id := (e[1] as Pedestrian).get_instance_id()
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				var o: Variant = instance_from_id(id)
				if sys.alive(o):
					sys.say(o, ["Gesundheit!", "Gesundheit. Bleib mal weg damit."]))
			return


func _held(ped: Pedestrian) -> Dictionary:
	var carry: AlltagCarry = sys.part("carry")
	for it: Dictionary in (carry.items_of(ped) if carry != null else []):
		if it["hold"] == "level":
			return it
	return {}


func lose_item(_a: Dictionary, ped: Pedestrian) -> void:
	var it := _held(ped)
	if not it.is_empty():
		(sys.part("carry") as AlltagCarry).let_fall(ped, it, Vector3.ZERO, "ungeschickt")


## Abgebissen: Es wird kleiner, Krümel fallen, am Ende bleibt das Papier
func bite(a: Dictionary, ped: Pedestrian) -> void:
	var it := _held(ped)
	if it.is_empty():
		return
	it["bites"] = int(it.get("bites", 0)) + 1
	var drops: AlltagDrops = sys.part("drops")
	if drops != null:
		drops.crumb(ped.global_position)
	(it["node"] as Node3D).visible = true
	it["size"] = 1.0 - 0.09 * int(it["bites"])
	if int(it["bites"]) < 4:
		return
	var paper: bool = it["kind"] == "doener"
	(sys.part("carry") as AlltagCarry).remove(ped, it)
	if paper:
		var id := ped.get_instance_id()
		a["then"] = func() -> void:
			var o: Variant = instance_from_id(id)
			if sys.alive(o):
				_paper(o)


## Das leere Papier: wer einen Mülleimer sieht, geht hin; ein paar lassen es einfach fallen
func _paper(ped: Pedestrian) -> void:
	var bin := _target(ped, "bin")
	if not bin.is_empty() and sys.is_free(ped) and sys.rng.randf() < 0.8 and start(ped, "wegwerfen"):
		var a: Dictionary = active.back()
		a["prop"] = hold_prop(ped, "knaeuel_0")
	elif start(ped, "fallenlassen"):
		var a: Dictionary = active.back()
		a["prop"] = hold_prop(ped, "knaeuel_0")


func throw_away(a: Dictionary, ped: Pedestrian) -> void:
	drop_prop(ped, a["prop"])
	a["prop"] = {}
	sys.sound("papier", ped.global_position + Vector3(0, 1, 0), -4.0)
	sys.count("binned")


func litter(a: Dictionary, ped: Pedestrian) -> void:
	var it: Dictionary = a["prop"]
	var drops: AlltagDrops = sys.part("drops")
	if it.is_empty() or drops == null:
		return
	var xf := (it["node"] as Node3D).global_transform
	drop_prop(ped, it)
	a["prop"] = {}
	drops.drop("knaeuel_0", xf, Vector3(0, 0.2, 0))
	drops.crumb(xf.origin)
	sys.count("littered")
	Events.send("alltag_litter", {"pos": xf.origin, "kind": "knaeuel_0"})


## Karneval: eine Handvoll Kamelle in deine Richtung
func throw_sweets(_a: Dictionary, ped: Pedestrian) -> void:
	var drops: AlltagDrops = sys.part("drops")
	if drops == null:
		return
	var from := ped.global_position + Vector3(0, 1.7, 0)
	var to := sys.player_pos() - ped.global_position
	to = Vector3(to.x, 0, to.z).limit_length(7.0)
	for i in 6:
		var v := to * sys.rng.randf_range(0.75, 1.1) + Vector3(sys.rng.randf_range(-0.8, 0.8), 3.2, sys.rng.randf_range(-0.8, 0.8))
		drops.drop("kamelle_%d" % (i % 3) if i < 5 or sys.rng.randf() < 0.6 else "strueusschen", Transform3D(Basis(Vector3.UP, i), from), v)
	sys.count("sweets")


# ------------------------------------------------------------------------------------------------ Der Bahn hinterher

func _on_arrived(d: Dictionary) -> void:
	var pos: Vector3 = d["pos"]
	if pos.distance_to(sys.player_pos()) > 45.0 or sys.indoors():
		return
	var stops: Array = _spots.get("ticket", [])
	for e: Array in sys.near(pos, 34.0):
		var ped: Pedestrian = e[1]
		if float(e[0]) > 14.0 and sys.is_free(ped) and not busy(ped) and _hands_ok(ped) and not bool(ped.look.get("old", false)):
			var near := pos
			var best := 30.0
			for s: Array in stops:                         # auf den Bahnsteig, nicht ins Gleis
				if (s[0] as Vector3).distance_to(pos) < best:
					best = (s[0] as Vector3).distance_to(pos)
					near = (s[0] as Vector3) + (s[1] as Vector3)
			if best < 30.0 and start(ped, "bahn_kriegen", [], [NavPoints.closest(sys.map(), near), pos]):
				_trams[int(d["track"])] = ped.get_instance_id()
				return


func _on_departed(d: Dictionary) -> void:
	var id := int(_trams.get(int(d["track"]), 0))
	_trams.erase(int(d["track"]))
	var v: Variant = instance_from_id(id) if id != 0 else null
	if not sys.alive(v):
		return
	var ped := v as Pedestrian
	for a: Dictionary in active.duplicate():
		if a["id"] == id and a["key"] == "bahn_kriegen":
			_end(a, false)
			sys.let_go(ped)
			if ped.state in [S.STAND, S.ORDER]:
				start(ped, "bahn_weg", [], [ped.global_position, d["pos"]])


# ------------------------------------------------------------------------------------------------ Testmenü

func cheats(add: Callable, _place: Callable) -> void:
	for key: String in D.DOINGS:
		var k := key
		add.call("Alltag: Handlungen", k.capitalize(), func() -> String:
			var pool := sys.near(sys.player_pos(), 26.0).filter(func(e: Array) -> bool: return sys.is_free(e[1]))
			for e: Array in pool:
				var need: Array = (D.DOINGS[k] as Dictionary).get("needs", [])
				var carry: AlltagCarry = sys.part("carry")
				if carry != null and not need.is_empty() and carry.items_of(e[1]).is_empty():
					carry.give(e[1], need[0])
				var tgt: Array = []
				if not (D.DOINGS[k] as Dictionary).has("near"):
					tgt = [sys.player_pos(), sys.player_pos()]
				if start(e[1], k, pool, tgt):
					return "Schau, %.0f m weiter." % e[0]
			return "Gerade ist niemand Passendes in der Nähe.")
