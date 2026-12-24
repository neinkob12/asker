extends Node3D
## Leute vor den Läden (Auftrag 69, docs/hausleben.md): Jemand kommt aus der Tür, kurbelt die Markise, trägt die Auslage hinaus, fegt, wischt die Scheibe,
## gießt die Blumen, dreht das Schild um, schaut in den Regen, schimpft. Danach geht er wieder hinein.
## `ask(task, shop, info) -> bool` bittet um eine Arbeit (andere Teile: Markisen, Auslagen, Türschilder), `CHORES` sind die, die sie von selbst tun.
## Eine Arbeit ist eine Liste von Schritten (`_steps_*`): ["go", Punkte, Tempo], ["face", Winkel], ["do", Haltung, Sekunden, Angaben], ["until", Haltung, Bedingung, höchstens, Angaben],
## ["act", Zeitvertreib, Sekunden], ["call", Aufruf], ["say", Text]. Die Figuren kommen aus dem Vorrat (`FigureReserve`). Wer erschrickt, lässt alles liegen und läuft davon.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")
const Reserve := preload("res://scripts/wanted/figure_reserve.gd")
const KIND := "hausleben"

var crew: Array[Dictionary] = []
var places := {}                         # Laden-Kennung -> {key, xf, plan, def, kind, solids, shop}
var stats := {"asked": 0, "came": 0, "done": 0, "lost": 0, "err": 0.0}
var heaps: Array[Dictionary] = []        # Kehrhaufen: {node, size, by, t}
var _sys: HauslebenSystem
var _t := 0.0
var _chore_t := 6.0
var _rng := RandomNumberGenerator.new()
var _film: ShaderMaterial
var _said := 0.0


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	_rng.randomize()
	var fronts := get_tree().get_first_node_in_group(ShopFronts.GROUP) as ShopFronts
	if fronts == null:
		return
	var defs := {}
	for s in ShopKinds.shops():
		defs[String(s["id"])] = ShopKinds.def_of(s)
	for it: Dictionary in fronts.items:
		var id := String(it["shop"])
		var plan := RoomPlan.of(id)
		if plan.is_empty() or not defs.has(id):
			continue
		var goods: Variant = it.get("goods")
		places[id] = {"key": String(it["key"]), "shop": id, "kind": String(it.get("kind", plan["kind"])), "def": defs[id], "plan": plan,
				"xf": Transform3D(Basis(Vector3.UP, float(it["yaw"])), Vector3(float(it["x"]), ShopFronts.FLOOR, float(it["z"]))),
				"solids": (goods as Dictionary)["solid"] if goods is Dictionary else [], "next": 0.0}
	var r := Reserve._of(_sys.game)
	if r != null and not (r.get("kinds") as Dictionary).has(KIND):
		r.call("add_kind", KIND, self, B.HELP_RESERVE, "clerk", 69000, func(o: Pedestrian) -> void: HelferHand.attach(o))
	HelferDing.mesh("besen")
	HelferDing.mesh("eimer")
	HelferDing.mesh("haufen")
	_film = ShaderMaterial.new()
	_film.shader = preload("res://shaders/hausleben_wisch.gdshader")
	Events.on("weapon_fired", _on_shot)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_shot)


func clear() -> void:
	for c in crew.duplicate():
		_free(c)
	for h in heaps:
		(h["node"] as Node).queue_free()
	heaps.clear()
	for p: Dictionary in places.values():
		p["next"] = 0.0


# --- Anfragen ---------------------------------------------------------------------------------------------------------------------------------

## Hat jemand Zeit? `task`: crank, scold, goods, sign, sweep, wipe, water, rain, smoke, call (nur heraustreten).
func ask(task: String, shop: String, info := {}) -> bool:
	stats["asked"] += 1
	var p: Dictionary = places.get(shop, {})
	if p.is_empty() or not _sys.allowed("helfer") or _sys.jumped:
		return false
	var there := _of(shop)
	if not there.is_empty():                                  # steht schon draußen: macht das als Nächstes
		if task == "scold" and there["job"] != "scold" and there["job"] != "goods":
			(there["steps"] as Array).push_front(["say", info.get("text", "He!")])
			return true
		if (there["queue"] as Array).size() < 2 and task != "scold" and task != "rain":
			there["queue"].append([task, info])
			return true
		return false
	if crew.size() >= B.HELP_MAX:
		return false
	var d := (p["xf"] as Transform3D).origin.distance_to(_sys.player_pos())
	if d > B.HELP_RANGE:
		return false
	var from := _inside(p)
	if from.is_empty():
		return false
	var steps: Array = call("_steps_" + task, p, info)
	if steps.is_empty():
		return false
	var ped: Pedestrian = Reserve.civilian(_sys.game, KIND, self, 69000 + _rng.randi() % 900, from[0])
	ped.set_meta("keep_live", true)
	_sys.trade(ped)
	var hand := ped.skeleton.get_node_or_null("HelferHand") as HelferHand
	if hand == null:
		hand = HelferHand.attach(ped)
	ped.look_yaw = atan2((from[-1] - from[0]).x, (from[-1] - from[0]).z)
	ped.face(ped.look_yaw)
	ped.stand_still(false)
	ped.cam_dist = d
	var c := {"ped": ped, "hand": hand, "place": p, "job": task, "steps": [["go", from, 1.25]] + steps, "queue": [], "t": 0.0, "on": false, "info": info,
			"loose": [], "piece": null, "health": ped.health}
	crew.append(c)
	stats["came"] += 1
	return true


func _of(shop: String) -> Dictionary:
	for c in crew:
		if c["place"]["shop"] == shop:
			return c
	return {}


## Der Weg aus dem Laden: von vor der Theke durch die Tür. Fern genug und ohne Raum: gleich an der Tür.
func _inside(p: Dictionary) -> PackedVector3Array:
	var plan: Dictionary = p["plan"]
	var xf := RoomPlan.xf(plan)
	var d := (p["xf"] as Transform3D).origin.distance_to(_sys.player_pos())
	var built := _sys.shops != null and bool(_sys.shops.call("room_ready", p["shop"]))
	if RoomPlan.at(_sys.player_pos()) == String(p["shop"]):
		return PackedVector3Array()
	if built:
		return PackedVector3Array([xf * RoomPlan.way_end(plan), xf * RoomPlan.door(plan, -0.8), xf * RoomPlan.door(plan, 0.9)])
	if d > B.HELP_DOOR_FROM or not _in_view(p["xf"].origin + Vector3(0, 1, 0)):
		return PackedVector3Array([xf * RoomPlan.door(plan, 0.25), xf * RoomPlan.door(plan, 0.9)])
	return PackedVector3Array()


func _in_view(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(at)


# --- Die Arbeiten -----------------------------------------------------------------------------------------------------------------------------

## Punkt vor dem Laden: `x` längs, `z` aus der Wand.
func _out(p: Dictionary, x: float, z: float) -> Vector3:
	return (p["xf"] as Transform3D) * Vector3(x, 0, z)


func _door_x(p: Dictionary) -> float:
	return ((p["xf"] as Transform3D).affine_inverse() * (RoomPlan.xf(p["plan"]) * RoomPlan.door(p["plan"], 0.3))).x


func _yaw(p: Dictionary) -> float:
	return (p["xf"] as Transform3D).basis.get_euler().y


## Zur Stelle, erst gerade aus der Tür, dann am Laden entlang.
func _way(p: Dictionary, x: float, z: float, lane := 1.5) -> PackedVector3Array:
	var dx := _door_x(p)
	return PackedVector3Array([_out(p, dx, maxf(lane, 0.9)), _out(p, x, maxf(z, lane)), _out(p, x, z)]) if absf(x - dx) > 0.7 else PackedVector3Array([_out(p, x, z)])


func _steps_crank(p: Dictionary, info: Dictionary) -> Array:
	var m: Markise = info["markise"]
	var parts := _sys.part("markisen")
	var crank: Node3D = parts._cranks.get(m)
	if crank == null:
		return []
	var at := crank.global_transform * Vector3(-0.02, 0, 0.52)
	at.y = ShopFronts.FLOOR
	var local := (p["xf"] as Transform3D).affine_inverse() * at
	var grips := func() -> Array:
		if not is_instance_valid(crank):
			return []
		return [crank.call("grip"), crank.global_transform * Vector3(0, -1.04, 0)]
	return [["go", _way(p, local.x, local.z), 1.4], ["face", _yaw(p) + PI],
			["until", "crank", func() -> bool:
				if m.goal == m.out or m.node == null:
					return true
				m.cranked = 0.2
				return false, 40.0, {"grip": grips}],
			["face", _yaw(p) + PI * 0.75], ["act", "look", 1.2]]


func _steps_scold(_p: Dictionary, info: Dictionary) -> Array:
	return [["call", func(c: Dictionary) -> void: c["hand"].begin("point")], ["watch", 0.4], ["say", info.get("text", "He!")], ["watch", 2.6],
			["call", func(c: Dictionary) -> void: c["hand"].begin("")], ["watch", 1.0]]


func _steps_call(_p: Dictionary, info: Dictionary) -> Array:
	return [["watch", 0.6], ["say", info.get("text", "Moin!")], ["watch", 2.0]]


func _steps_sweep(p: Dictionary, _info: Dictionary) -> Array:
	var free := _free_x(p, 0.5, 1.0)
	if free.is_empty():
		return []
	free.sort()
	var out: Array = [["call", func(c: Dictionary) -> void: c["hand"].begin("broom_walk")]]
	var z := 1.35
	for x: float in [free[0], free[free.size() >> 1], free[-1]]:
		out.append(["go", _way(p, x, z), 1.0])
		out.append(["face", _yaw(p) + HauslebenSystem.luck(p["shop"], int(x * 10)) * 0.8 - 0.4])
		out.append(["call", _heap_at])
		out.append(["do", "sweep", _rng.randf_range(6.0, 9.0), {"heap": true}])
		out.append(["call", func(c: Dictionary) -> void: c["hand"].begin("broom_walk")])
		z = 1.6 if z < 1.5 else 1.35
	out.append(["call", _heap_away])
	return out


func _steps_wipe(p: Dictionary, _info: Dictionary) -> Array:
	var panes := _panes(p)
	if panes.is_empty():
		return []
	var out: Array = []
	var bucket := [null]
	for k in mini(panes.size(), 2):
		var x: float = panes[(k + int(HauslebenSystem.luck(p["shop"], 4) * 9.0)) % panes.size()]
		out.append(["go", _way(p, x, 0.64), 1.2])
		out.append(["face", _yaw(p) + PI])
		if k == 0:
			out.append(["call", func(c: Dictionary) -> void:
				bucket[0] = _lay(c, "eimer", _out(p, x + 0.55, 0.42))
				HausTon.at(self, "auslage_ab", bucket[0].global_position, -12.0, 18.0)])
		out.append(["do", "wipe", _rng.randf_range(9.0, 14.0), {"wall": 0.60, "pane": _out(p, x, 0.04)}])
	out.append(["call", func(c: Dictionary) -> void:
		if is_instance_valid(bucket[0]):
			(bucket[0] as Node).queue_free()
			c["loose"].erase(bucket[0])])
	return out


func _steps_water(p: Dictionary, _info: Dictionary) -> Array:
	var out: Array = []
	for s: Array in p["solids"]:
		if String(FrontThings.stand_kind(Vector3(s[3], s[4], s[5]))) != "flowers" or out.size() > 5:
			continue
		out.append(["go", _way(p, float(s[0]) + 0.1, float(s[2]) + float(s[5]) * 0.5 + 0.42, float(s[2]) + 1.1), 1.2])
		out.append(["face", _yaw(p) + PI])
		out.append(["do", "water", _rng.randf_range(5.0, 7.0), {}])
	return out


func _steps_rain(p: Dictionary, _info: Dictionary) -> Array:
	return [["face", _yaw(p)], ["act", "look", 5.0], ["say", ["Na toll.", "Schon wieder …", "Dat hört auch nimmer auf."][_rng.randi() % 3]], ["act", "hips", 6.0]]


func _steps_smoke(p: Dictionary, _info: Dictionary) -> Array:
	var free := _free_x(p, 0.5)
	if free.is_empty():
		return []
	return [["go", _way(p, free[_rng.randi() % free.size()], 0.55, 1.0), 1.1], ["face", _yaw(p)], ["act", "smoke", _rng.randf_range(16.0, 24.0)]]


func _steps_sign(p: Dictionary, info: Dictionary) -> Array:
	var at: Vector3 = (p["xf"] as Transform3D).affine_inverse() * (info["at"] as Vector3)
	return [["go", _way(p, at.x + 0.05, 0.62, 1.0), 1.2], ["face", _yaw(p) + PI], ["do", "sign", 0.7, {"wall": 0.58}], ["call", func(_c: Dictionary) -> void: (info["turn"] as Callable).call()],
			["do", "sign", 1.0, {"wall": 0.58}]]


func _steps_goods(_p: Dictionary, info: Dictionary) -> Array:
	return (info["steps"] as Callable).call()


# --- Hilfen für die Arbeiten -----------------------------------------------------------------------------------------------------------------

## Stellen vor dem Laden, an denen nichts steht; `past`: Was nur bis zu diesem Abstand von der Wand reicht, stört nicht (gefegt wird davor).
func _free_x(p: Dictionary, half: float, past := 0.0) -> Array:
	var out := []
	var w := float(p["plan"]["w"]) * 0.5 - 0.5
	var x := -w
	while x <= w:
		var ok := true
		for s: Array in p["solids"]:
			if float(s[2]) + float(s[5]) * 0.5 > past and absf(float(s[0]) - x) < float(s[3]) * 0.5 + half:
				ok = false
		if ok:
			out.append(x)
		x += 0.6
	return out


## Fenster, vor denen man stehen kann (Mitte, Laden-Koordinaten).
func _panes(p: Dictionary) -> Array:
	var out := []
	var to: Transform3D = (p["xf"] as Transform3D).affine_inverse() * RoomPlan.xf(p["plan"])
	for s: Array in p["plan"].get("spans", []):
		var n := maxi(1, int((float(s[1]) - float(s[0])) / 1.5))
		for i in n:
			var x := (to * Vector3(lerpf(s[0], s[1], (i + 0.5) / n), 0, float(p["plan"]["d"]) * 0.5)).x
			if (p["solids"] as Array).all(func(q: Array) -> bool: return absf(float(q[0]) - x) > float(q[3]) * 0.5 + 0.55):
				out.append(x)
	return out


func _lay(c: Dictionary, kind: String, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = HelferDing.mesh(kind)
	mi.visibility_range_end = 40.0
	add_child(mi)
	mi.global_position = at
	mi.rotation.y = _rng.randf() * TAU
	c["loose"].append(mi)
	return mi


func _heap_at(c: Dictionary) -> void:
	var ped: Pedestrian = c["ped"]
	var at := ped.global_position + Basis(Vector3.UP, c["place"]["xf"].basis.get_euler().y) * Vector3(0.45, 0.012, 0.80)
	at.y = ShopFronts.FLOOR + 0.004
	if not (c.get("heap") is Dictionary):
		var mi := _lay(c, "haufen", at)
		c["loose"].erase(mi)
		mi.scale = Vector3.ONE * 0.2
		c["heap"] = {"node": mi, "size": 0.2, "by": c["place"]["shop"], "kicked": 0.0}
		heaps.append(c["heap"])
	else:
		(c["heap"]["node"] as Node3D).create_tween().tween_property(c["heap"]["node"], "global_position", at, 2.0)


func _heap_away(c: Dictionary) -> void:
	c["hand"].begin("")
	if c.get("heap") is Dictionary:
		_drop_heap(c["heap"])
		c["heap"] = null


func _drop_heap(h: Dictionary) -> void:
	heaps.erase(h)
	var n: Node3D = h["node"]
	if is_instance_valid(n):
		var tw := n.create_tween()
		tw.tween_property(n, "scale", Vector3.ONE * 0.05, 0.6)
		tw.tween_callback(n.queue_free)


func _puff(at: Vector3) -> void:
	var details: Variant = _sys.game.systems.get("details") if _sys.game.get("systems") != null else null
	if details == null:
		return
	var air: Variant = details.get("parts").get("air") if details.get("parts") != null else null
	if air != null and DetailsSystem.level() < 3:
		(air as Object).call("puff", "breath", at + Vector3(0, 0.05, 0), Vector3(0.1, 0.15, 0.1), 0.45)


# --- Ablauf ---------------------------------------------------------------------------------------------------------------------------------------

func pace() -> int:
	return 1 if not crew.is_empty() or not heaps.is_empty() else 8


func tick(delta: float) -> void:
	_said = maxf(_said - delta, 0.0)
	for i in range(crew.size() - 1, -1, -1):
		_run(crew[i], delta)
	if not heaps.is_empty():
		_tick_heaps(delta)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	_chore_t -= 0.5
	if _chore_t <= 0.0:
		_chore_t = _rng.randf_range(B.HELP_EVERY.x, B.HELP_EVERY.y)
		if not _sys.crowded():
			_chore()


func _run(c: Dictionary, delta: float) -> void:
	var ped: Pedestrian = c["ped"] if is_instance_valid(c["ped"]) else null
	if ped == null or not ped.is_inside_tree():
		_let_go(c, false)
		return
	if ped.dead or ped.health < float(c["health"]) or not ped.state in [Pedestrian.State.ORDER, Pedestrian.State.STAND, Pedestrian.State.PAUSE]:
		_let_go(c, true)
		return
	var hand: HelferHand = c["hand"]
	_thin(c, ped, delta)
	stats["err"] = maxf(float(stats["err"]) * 0.999, hand.err)
	var steps: Array = c["steps"]
	if steps.is_empty():
		_next_job(c)
		return
	var s: Array = steps[0]
	var fresh: bool = not c["on"]
	c["on"] = true
	c["t"] = 0.0 if fresh else float(c["t"]) + delta
	var t: float = c["t"]
	var done := false
	match String(s[0]):
		"go":
			if fresh:
				ped.walk_path(s[1], float(s[2]))
			done = ped.state == Pedestrian.State.STAND or t > 16.0
		"face":
			done = _turn(ped, float(s[1])) or t > 1.6
		"do":
			if fresh:
				hand.begin(s[1], s[3])
			_hold(ped)
			_work(c, s[1], s[3], delta)
			done = t > float(s[2])
			if done and (steps.size() < 2 or steps[1][0] != "do"):
				hand.begin("")
		"until":
			if fresh:
				hand.begin(s[1], s[4])
			_hold(ped)
			done = (t > 0.5 and bool((s[2] as Callable).call())) or t > float(s[3])
			if done:
				hand.begin("")
		"act":
			if fresh:
				ped.begin_act(s[1])
				ped.act_time = 1.0e9
			_hold(ped)
			done = t > float(s[2])
			if done:
				ped.stand_still(false)
		"watch":
			_turn(ped, ped.yaw_to(_sys.player_pos()))
			done = t > float(s[1])
		"call":
			(s[1] as Callable).call(c)
			done = true
		"say":
			_say(ped, s[1])
			done = true
		"tick":                                             # eigener Ablauf je Bild (Auslagen): gibt true zurück, wenn er fertig ist
			_hold(ped)
			done = bool((s[1] as Callable).call(c, t, delta)) or t > 12.0
	if c.get("follow") is Callable and (c["follow"] as Callable).is_valid():
		(c["follow"] as Callable).call(c, delta)
	if done:
		if not steps.is_empty() and steps[0] == s:
			steps.pop_front()
		c["on"] = false


## Etwas weiter weg reicht die halbe Bildrate für Haltung und Hände.
## Wer dabei steht, wird auch nur in jedem zweiten Bild gerechnet, von hier aus mit der Zeit beider Bilder.
static func _thin(c: Dictionary, ped: Pedestrian, delta: float) -> void:
	if ped.cam_dist > 10.0:
		ped.lod_every = maxi(ped.lod_every, 2 if ped.cam_dist < 24.0 else 3)
	var slow := ped.cam_dist > 8.0 and ped.state == Pedestrian.State.STAND
	ped.set_physics_process(not slow)
	c["due"] = float(c.get("due", 0.0)) + delta if slow else 0.0
	c["odd"] = not bool(c.get("odd", false))
	if slow and c["odd"]:
		ped.lod_every = 1                              # diese Bilder sind schon jedes zweite
		ped._physics_process(minf(c["due"], 0.1))
		c["due"] = 0.0


## Steht still und schaut dorthin, wo gearbeitet wird.
func _hold(ped: Pedestrian) -> void:
	if ped.state == Pedestrian.State.STAND:
		ped.stand_timer = 9.0
		ped.act_time = maxf(ped.act_time, 5.0)
		ped.watch_player = false


func _turn(ped: Pedestrian, yaw: float) -> bool:
	if ped.state != Pedestrian.State.STAND:
		ped.stand_still(false)
	ped.stand_yaw = yaw
	_hold(ped)
	return absf(wrapf(ped.look_yaw - yaw, -PI, PI)) < 0.07


func _next_job(c: Dictionary) -> void:
	while not (c["queue"] as Array).is_empty():
		var q: Array = c["queue"].pop_front()
		var steps: Array = call("_steps_" + String(q[0]), c["place"], q[1])
		if not steps.is_empty():
			c["job"] = q[0]
			c["info"] = q[1]
			c["steps"] = steps
			return
	if c["job"] != "home":
		stats["done"] += 1
		c["job"] = "home"
		c["hand"].begin("")
		var p: Dictionary = c["place"]
		var xf := RoomPlan.xf(p["plan"])
		var way := PackedVector3Array([xf * RoomPlan.door(p["plan"], 1.0), xf * RoomPlan.door(p["plan"], 0.3)])
		if _sys.shops != null and bool(_sys.shops.call("room_ready", p["shop"])):
			way.append(xf * RoomPlan.door(p["plan"], -0.8))
			way.append(xf * RoomPlan.way_end(p["plan"]))
		c["steps"] = [["go", way, 1.25]]
		return
	_free(c)


func _work(c: Dictionary, name_: String, info: Dictionary, delta: float) -> void:
	var hand: HelferHand = c["hand"]
	var ped: Pedestrian = c["ped"]
	if hand.strokes != int(c.get("strokes", -1)):
		c["strokes"] = hand.strokes
		if hand.strokes > 0:
			match name_:
				"sweep":
					var at := hand.tool.global_position
					HausTon.at(self, "fegen", at, -7.0, 24.0)
					_puff(at)
					if c.get("heap") is Dictionary:
						var h: Dictionary = c["heap"]
						h["size"] = minf(float(h["size"]) + 0.055, 1.0)
						if is_instance_valid(h["node"]):
							(h["node"] as Node3D).scale = Vector3(h["size"], h["size"], h["size"])
				"wipe":
					HausTon.at(self, "wischen", ped.global_position + Vector3(0, 1.5, 0), -11.0, 14.0)
	if name_ == "wipe":
		var film: MeshInstance3D = c.get("film") if is_instance_valid(c.get("film")) else null
		if film == null and info.has("pane"):
			film = _wet(info["pane"], _yaw(c["place"]))
			c["film"] = film
		if bool(info.get("spray", false)) and not bool(c.get("sprayed", false)):
			HausTon.at(self, "spruehen", ped.global_position + Vector3(0, 1.4, 0), -9.0, 12.0)
		c["sprayed"] = info.get("spray", false)
		if film != null:
			var wet: float = film.get_meta("wet", 0.0)
			wet = move_toward(wet, 1.0 if float(c["t"]) < 6.0 else 0.0, delta * (0.5 if float(c["t"]) < 6.0 else 0.12))
			film.set_meta("wet", wet)
			film.set_instance_shader_parameter("nass", wet)
	elif name_ == "water":
		if not is_instance_valid(c.get("pour")):
			var pour := MeshInstance3D.new()
			pour.mesh = _pour_mesh()
			add_child(pour)
			c["pour"] = pour
			c["loose"].append(pour)
			c["pour_sound"] = HausTon.loop(pour, "giessen", ped.global_position, -9.0, 14.0)
		var tip: float = info.get("tip", 0.0)
		var pour2: MeshInstance3D = c["pour"]
		pour2.visible = tip > 0.35 and float(c["t"]) < 4.6
		pour2.global_transform = Transform3D(Basis(Vector3.UP, ped.look_yaw), hand.tool.global_transform * Vector3(0, -0.03, 0.385))
		if is_instance_valid(c.get("pour_sound")):
			(c["pour_sound"] as AudioStreamPlayer3D).stream_paused = not pour2.visible


static var _pour: ArrayMesh
## Ein paar dünne Strahlen in einem Bogen nach unten.
static func _pour_mesh() -> ArrayMesh:
	if _pour != null:
		return _pour
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 11:
		var v := Vector3(rng.randf_range(-0.16, 0.16), 0.15, 0.55 + rng.randf_range(-0.15, 0.2))
		var last := Vector3(rng.randf_range(-0.025, 0.025), rng.randf_range(-0.02, 0.02), 0)
		for k in 5:
			var q := last + v * 0.055
			v.y -= 9.81 * 0.055
			ClerkProps._rod(st, last, q, 0.0019, Color(0.80, 0.87, 0.92, 0.55), 4, 0.0016)
			last = q
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	st.set_material(mat)
	_pour = st.commit()
	return _pour


## Der nasse Film auf der Scheibe, er trocknet von den Rändern her.
func _wet(at: Vector3, yaw: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 0.95)
	mi.mesh = q
	mi.material_override = _film
	mi.visibility_range_end = 16.0
	add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 1.45, 0))
	mi.set_instance_shader_parameter("nass", 0.0)
	get_tree().create_timer(40.0).timeout.connect(mi.queue_free)
	return mi


## Wer durch den Kehrhaufen läuft, verteilt ihn, und wer ihn gefegt hat, sieht das.
func _tick_heaps(delta: float) -> void:
	var at := _sys.player_pos()
	for h in heaps.duplicate():
		var n: Node3D = h["node"] if is_instance_valid(h["node"]) else null
		if n == null:
			heaps.erase(h)
			continue
		h["kicked"] = maxf(float(h["kicked"]) - delta, 0.0)
		if float(h["size"]) > 0.35 and float(h["kicked"]) <= 0.0 and Vector2(at.x - n.global_position.x, at.z - n.global_position.z).length() < 0.42 and absf(at.y - n.global_position.y) < 0.8:
			h["kicked"] = 3.0
			n.create_tween().tween_property(n, "scale", Vector3(1.5, 0.18, 1.5), 0.35)
			h["size"] = 0.3
			_puff(n.global_position)
			HausTon.at(self, "fegen", n.global_position, -5.0, 20.0)
			Events.send("kehrhaufen_zertreten", {"pos": n.global_position, "shop": h["by"]})
			var c := _of(h["by"])
			if not c.is_empty():
				_say(c["ped"], ["Mensch, da hab ich gerade gefegt!", "Augen auf! Jetzt fang ich noch mal an.", "Danke auch. Wirklich, danke."][_rng.randi() % 3])


func _say(ped: Pedestrian, text: String) -> void:
	var feel: Variant = _sys.game.systems.get("feel") if _sys.game.get("systems") != null else null
	if _said > 0.0 or feel == null or ped.global_position.distance_to(_sys.player_pos()) > 14.0 or not bool(feel.call("quiet")):
		return
	_said = 4.0
	feel.call("say", "Im Laden", text, ped)


# --- Ende -----------------------------------------------------------------------------------------------------------------------------------------

## Erschrocken, getroffen, tot: Werkzeug weg, die Figur gehört jetzt der Straße.
func _let_go(c: Dictionary, alive: bool) -> void:
	crew.erase(c)
	stats["lost"] += 1
	_tidy(c)
	if not alive:
		return
	var ped: Pedestrian = c["ped"]
	c["hand"].drop()
	ped.remove_meta("keep_live")
	ped.remove_meta("reserve")
	ped.role = "civil"
	c["place"]["next"] = _sys.clock() + 2.0
	if _sys.shops != null and _sys.shops.has_method("adopt_stroller") and not ped.dead and ped.on_feet():
		var state := ped.state
		_sys.shops.call("adopt_stroller", ped)
		if state == Pedestrian.State.FLEE:
			ped.panic(_sys.player_pos())
	else:
		get_tree().create_timer(60.0).timeout.connect(ped.queue_free)


## Fertig und wieder drinnen.
func _free(c: Dictionary) -> void:
	crew.erase(c)
	_tidy(c)
	if not is_instance_valid(c["ped"]):
		return
	var ped: Pedestrian = c["ped"]
	c["hand"].drop()
	ped.remove_meta("keep_live")
	ShopRoom.light_figure(ped, false)
	var r := Reserve._of(_sys.game)
	if r != null and ped.has_meta("reserve"):
		r.call("give", ped)
	else:
		ped.queue_free()


func _tidy(c: Dictionary) -> void:
	if is_instance_valid(c["ped"]):
		(c["ped"] as Node).set_physics_process(true)
	for n: Variant in c["loose"]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	if c.get("heap") is Dictionary:
		_drop_heap(c["heap"])
	if c.get("lost") is Callable and (c["lost"] as Callable).is_valid():
		(c["lost"] as Callable).call(c)
	if c["job"] == "crank" and c["info"].has("markise"):
		(c["info"]["markise"] as Markise).manned = false
	for q: Array in c["queue"]:
		if q[0] == "crank":
			(q[1]["markise"] as Markise).manned = false


func _on_shot(d: Dictionary) -> void:
	for c in crew:
		if is_instance_valid(c["ped"]) and (c["ped"] as Node3D).global_position.distance_to(d.get("pos", Vector3.INF)) < 40.0 and (c["ped"] as Pedestrian).state != Pedestrian.State.FLEE:
			(c["ped"] as Pedestrian).panic(d["pos"])


# --- Von selbst -----------------------------------------------------------------------------------------------------------------------------------

func _chore() -> void:
	if crew.size() >= B.HELP_MAX - 2:                       # die anderen bleiben für Markisen, Auslagen und Tische; jede Figur kostet
		return
	var at := _sys.player_pos()
	var list := []
	for p: Dictionary in places.values():
		var d := (p["xf"] as Transform3D).origin.distance_to(at)
		if d < B.HELP_CHORE_RANGE and float(p["next"]) < _sys.clock() and _sys.open_at(p["def"]) and _of(p["shop"]).is_empty():
			list.append([d * _rng.randf_range(0.6, 1.4), p])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in list.slice(0, 4):
		var p: Dictionary = e[1]
		var task := _pick(p)
		if task != "" and ask(task, p["shop"]):
			p["next"] = _sys.clock() + _rng.randf_range(B.HELP_AGAIN.x, B.HELP_AGAIN.y)
			return


func _pick(p: Dictionary) -> String:
	var total := 0.0
	var fit := []
	for name_: String in B.CHORES:
		var c: Dictionary = B.CHORES[name_]
		if _sys.rain < float(c.get("rain_from", 0.0)) or _sys.rain > float(c.get("rain_to", 1.0)) or _sys.night > float(c.get("night_to", 1.0)):
			continue
		if c.has("kinds") and not String(p["kind"]) in c["kinds"]:
			continue
		total += float(c["w"])
		fit.append([name_, float(c["w"])])
	var r := _rng.randf() * total
	for f: Array in fit:
		r -= f[1]
		if r <= 0.0:
			return f[0]
	return ""


func cheats(add: Callable, _place: Callable) -> void:
	for e: Array in [["Jemand fegt vor dem Laden", "sweep"], ["Jemand putzt die Scheibe", "wipe"], ["Blumen gießen", "water"], ["Raucherpause vor der Tür", "smoke"]]:
		add.call("Hausleben", e[0], func() -> String:
			var list := places.values()
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["xf"].origin.distance_squared_to(_sys.player_pos()) < b["xf"].origin.distance_squared_to(_sys.player_pos()))
			for p: Dictionary in list.slice(0, 12):
				if _of(p["shop"]).is_empty() and _sys.open_at(p["def"]) and ask(e[1], p["shop"]):
					return "Gleich kommt jemand aus dem Laden, %d m von hier" % roundi(p["xf"].origin.distance_to(_sys.player_pos()))
			return "Hier in der Nähe hat gerade kein passender Laden offen")
