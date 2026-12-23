extends Node3D
## Zufallsereignisse, in die man eingreifen kann (Auftrag 56). Was passiert, steht in `HappenDefs`; hier läuft es ab: ein Ort in der Nähe
## (nicht vor der Nase), Figuren aus dem Vorrat, Sätze in Hörweite, E öffnet die Auswahl. Höchstens eins zur Zeit, nie bei Fahndung,
## im Laden oder während jemand verhandelt. Wer angegriffen, bedroht oder verjagt wird, gehört ab da dem Spiel.

const FigureReserve := preload("res://scripts/wanted/figure_reserve.gd")
const D := HappenDefs.DEFS

var sys: Node
var game: Node
var now := {}                            # laufendes Ereignis: {id, def, pos, cast: [Pedestrian], t, heard, line, line_in, outcome, busy}
var leaving: Array = []                  # Figuren, die weggehen: [{ped, officer, t}]
var recent: Array = []
var _wait := FeelBalance.HAPPEN_FIRST
var _tick := 0.0
var _map := RID()
var _rng := RandomNumberGenerator.new()
var _seed := 5800
var _push := {}                          # Wagen wird angeschoben: {body, from, way, t, shove, then}
var _owed := 0                           # so viele Passanten weichen den Figuren des Ereignisses noch


class Handler extends RefCounted:
	var part: Node
	var index := 0

	func interact_hint(_player: Node) -> String:
		return String(part.call("hint_of", index))

	func interact(_player: Node) -> void:
		part.call("open", index)


func setup(s: Node) -> void:
	sys = s
	game = s.game
	_rng.seed = 5602
	_map = game.peds.region.get_world_3d().navigation_map
	FigureReserve.register(game, "szene", self, FeelBalance.CAST_RESERVE, 5800)
	Events.on("punch_hit", _on_hit)


func _exit_tree() -> void:
	Events.off("punch_hit", _on_hit)


func _process(delta: float) -> void:
	if not game.game_ready:
		return
	if not _push.is_empty():
		_tick_push(delta)
	if not now.is_empty():
		_run(delta)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	_tick_leaving(0.5)
	_swap_out()
	if not now.is_empty():
		return
	_wait -= 0.5
	if _wait > 0.0 or not _calm():
		return
	_wait = 5.0 if not _try_start() else _rng.randf_range(FeelBalance.HAPPEN_EVERY[0], FeelBalance.HAPPEN_EVERY[1])


## Passt gerade etwas? Nicht bei Fahndung, drinnen, in Bahn oder Auto, am Boden.
func _calm() -> bool:
	return sys.stars() == 0 and GameState.attention < 40.0 and not sys.indoors() and game.player_mode() == "" and not game.busy_scene and not GameState.down \
			and leaving.size() < 4


# ------------------------------------------------------------------------------------------------ Auswahl und Ort

func fits(id: String) -> bool:
	var d: Dictionary = D[id]
	var h := GameState.hour
	var a: float = d["hours"][0]
	var b: float = d["hours"][1]
	if not ((h >= a and h < b) or (b > 24.0 and h < b - 24.0)):
		return false
	if bool(d.get("dry", false)) and sys.rain() > 0.2:
		return false
	if d.has("start") and (_people() == null or _people().get("busker") != null):
		return false
	return not recent.has(id)


func _people() -> Node:
	var life: Variant = game.systems.get("life")
	return (life.get("parts") as Dictionary).get("people") if life != null else null


func _try_start() -> bool:
	var ids: Array = D.keys().filter(fits)
	var sum := 0.0
	for id: String in ids:
		sum += float(D[id]["weight"])
	var roll := _rng.randf() * sum
	for id: String in ids:
		roll -= float(D[id]["weight"])
		if roll <= 0.0:
			var at := _place(D[id])
			return at != Vector3.INF and start(id, at)
	return false


## Ein Platz auf dem Gehweg, 20 bis 48 m weg: entweder weit genug oder hinter dem Rücken. INF = gerade keiner.
func _place(d: Dictionary) -> Vector3:
	var p: Vector3 = game.player_pos()
	if String(d.get("near", "")) == "parked":
		var best := Vector3.INF
		var best_d: float = FeelBalance.HAPPEN_RING[1]
		for e: Variant in game.world.parked:
			var body: Variant = e.get("body") if e is Dictionary else e
			if not is_instance_valid(body):
				continue
			var c: Vector3 = (body as Node3D).global_position
			var dist := c.distance_to(p)
			if dist < FeelBalance.HAPPEN_RING[0] or dist >= best_d:
				continue
			var stand := NavPoints.closest(_map, c)
			if stand.distance_to(c) < 2.6 and _free(stand):
				best = stand
				best_d = dist
		return best
	for i in 10:
		var q := NavPoints.random_point_near(_map, p, FeelBalance.HAPPEN_RING[0], FeelBalance.HAPPEN_RING[1])
		if _free(q) and (q.distance_to(p) > FeelBalance.HAPPEN_HIDDEN or not sys.in_view(q + Vector3(0, 1, 0))):
			return q
	return Vector3.INF


## Genug Gehweg für die Szene und niemand steht schon da?
func _free(q: Vector3) -> bool:
	for off: Vector3 in [Vector3(1.0, 0, 0), Vector3(-1.0, 0, 0), Vector3(0, 0, 1.0), Vector3(0, 0, -1.0)]:
		var c := NavPoints.closest(_map, q + off)
		if Vector2(c.x - q.x - off.x, c.z - q.z - off.z).length() > 0.5:
			return false
	for n in get_tree().get_nodes_in_group("pedestrians"):
		if (n as Node3D).global_position.distance_to(q) < 2.5:
			return false
	return true


func start(id: String, at: Vector3) -> bool:
	if not now.is_empty() or not D.has(id):
		return false
	var d: Dictionary = D[id]
	var cast: Array = []
	for i in (d["cast"] as Array).size():
		var c: Dictionary = d["cast"][i]
		var pos := NavPoints.closest(_map, at + Vector3(float(c["at"][0]), 0.0, float(c["at"][1]))) if c.has("at") else at
		var ped: Pedestrian = null
		if String(c.get("kind", "")) == "officer":
			if game.patrol != null:
				ped = game.patrol.add_officer_at(pos, true)
		else:
			_seed += 1
			ped = FigureReserve.civilian(game, "szene", self, _seed, pos)
		if ped == null:
			for q: Pedestrian in cast:
				_let_go(q)
			return false
		var h := Handler.new()
		h.part = self
		h.index = i
		ped.set_meta("feel", id)
		ped.set_meta("interactable", h)
		cast.append(ped)
	now = {"id": id, "def": d, "pos": at, "cast": cast, "t": 0.0, "heard": -1.0, "line": 0, "line_in": 0.6, "busy": 0.0, "outcome": "vorbei", "after": false}
	for i in cast.size():
		_pose(i)
	_owed = cast.size()
	recent.append(id)
	if recent.size() > 4:
		recent.pop_front()
	sys.stats["happenings"] += 1
	_do(d.get("start", []))
	Events.send("marker_add", {"id": "feel:event", "pos": at, "label": "Da ist was los", "kind": "info", "icon": "info"})
	Events.send("happening_started", {"id": id, "pos": at})
	return true


## Figur `i` an ihren Platz: Zeitvertreib, Blick zur Mitte oder zu einer anderen Figur.
func _pose(i: int) -> void:
	var c: Dictionary = now["def"]["cast"][i]
	var ped: Pedestrian = now["cast"][i]
	if bool(c.get("down", false)):
		ped.set_meta("ems_done", true)            # der Rettungsdienst kommt erst, wenn ihn jemand ruft
		ped.stay_down = true
		ped.wounded = true
		ped.health = Balance.PED_HEALTH * 0.4
		ped.start_ragdoll(Vector3(0.6, 0.4, 0.2))
		return
	var to: Vector3 = now["pos"]
	if c.has("face"):
		to = (now["cast"][int(c["face"])] as Node3D).global_position
	elif (now["cast"] as Array).size() == 2:
		to = (now["cast"][1 - i] as Node3D).global_position
	if to.distance_to(ped.global_position) < 0.3:
		to = game.player_pos()
	ped.look_yaw = ped.yaw_to(to)
	ped.model.rotation.y = ped.look_yaw - ped.rotation.y
	ped.stand_yaw = ped.look_yaw
	ped.begin_act(String(c.get("act", "idle")))
	ped.act_time = 1.0e9
	ped.stand_timer = 1.0e9


# ------------------------------------------------------------------------------------------------ Ablauf

func _ped(i: int) -> Pedestrian:
	var v: Variant = (now["cast"] as Array)[i] if not now.is_empty() and i < (now["cast"] as Array).size() else null
	return v as Pedestrian if v != null and is_instance_valid(v) else null


func _run(delta: float) -> void:
	now["t"] = float(now["t"]) + delta
	var dist: float = (now["pos"] as Vector3).distance_to(game.player_pos())
	var defs: Array = now["def"]["cast"]
	for i in defs.size():
		var ped := _ped(i)
		if ped == null:
			finish("weg")
			return
		if bool(defs[i].get("run", false)):
			if float(now["heard"]) >= 0.0 and ped.state in [Pedestrian.State.STAND, Pedestrian.State.PAUSE, Pedestrian.State.WANDER]:
				ped.panic(game.player_pos() if ped.global_position.distance_to(game.player_pos()) < 12.0 else now["pos"])
		elif not bool(defs[i].get("down", false)) and ped.state not in [Pedestrian.State.STAND, Pedestrian.State.ORDER]:
			finish("gestört")                       # jemand flieht, liegt oder wird bedroht: das ist jetzt eine andere Geschichte
			return
	if float(now["t"]) > FeelBalance.HAPPEN_SECONDS + 60.0 or dist > FeelBalance.HAPPEN_LEAVE or (float(now["heard"]) < 0.0 and float(now["t"]) > FeelBalance.HAPPEN_SECONDS):
		finish("verpasst")
		return
	if float(now["heard"]) < 0.0:
		if dist < FeelBalance.HAPPEN_HEAR:
			now["heard"] = 0.0
		return
	now["heard"] = float(now["heard"]) + delta
	now["busy"] = maxf(float(now["busy"]) - delta, 0.0)
	var lines: Array = now["def"]["lines"]
	now["line_in"] = float(now["line_in"]) - delta
	if int(now["line"]) < lines.size() and float(now["line_in"]) <= 0.0 and sys.quiet() and dist < FeelBalance.HAPPEN_HEAR * 1.6:
		var l: Array = lines[int(now["line"])]
		now["line"] = int(now["line"]) + 1
		now["line_in"] = _rng.randf_range(FeelBalance.HAPPEN_LINE_EVERY[0], FeelBalance.HAPPEN_LINE_EVERY[1])
		_say(int(l[0]), String(l[1]))
	if not bool(now["after"]) and float(now["heard"]) >= float(now["def"]["after"][0]) and float(now["busy"]) <= 0.0:
		now["after"] = true
		_do(now["def"]["after"][1])


func _say(i: int, text: String) -> void:
	var ped := _ped(i)
	if ped != null:
		sys.say(String(now["def"]["cast"][i]["name"]), text, ped)


## Vorbei: alle gehen ihrer Wege.
func finish(outcome: String) -> void:
	if now.is_empty():
		return
	var ev := now
	now = {}
	for v: Variant in ev["cast"]:
		if is_instance_valid(v):
			_let_go(v as Pedestrian)
	Events.send("marker_remove", {"id": "feel:event"})
	Events.send("happening_ended", {"id": ev["id"], "pos": ev["pos"], "outcome": outcome})


func _let_go(ped: Pedestrian) -> void:
	if ped.has_meta("interactable"):
		ped.remove_meta("interactable")
	var officer := ped.is_in_group("officers")
	if officer and sys.stars() > 0:
		ped.remove_meta("block")                    # bleibt als Verstärkung bei der Streife
		ped.remove_meta("feel")
		return
	if officer:
		game.patrol.let_go(ped)
	leaving.append({"ped": ped, "officer": officer, "t": 0.0})
	if ped.state == Pedestrian.State.STAND:
		var away := NavPoints.random_point_near(_map, ped.global_position, 30.0, 70.0)
		ped.go_to(away, _rng.randf_range(1.2, 1.6))


## Wer weggeht, verschwindet erst, wenn man nicht hinsieht; wer stehen blieb, geht noch einmal los.
func _tick_leaving(dt: float) -> void:
	for e: Dictionary in leaving.duplicate():
		var v: Variant = e["ped"]
		if not is_instance_valid(v):
			leaving.erase(e)
			continue
		var ped := v as Pedestrian
		e["t"] = float(e["t"]) + dt
		var d := ped.global_position.distance_to(game.player_pos())
		var gone: bool = d > FeelBalance.HAPPEN_CLEAR and (d > 70.0 or not sys.in_view(ped.global_position + Vector3(0, 1, 0)))
		if gone and ped.state != Pedestrian.State.RAGDOLL and not ped.has_meta("ems_wait"):
			leaving.erase(e)
			ped.remove_meta("feel")
			var r: Node = game.patrol.get("reserve") if game.patrol != null else null
			if r != null and ped.has_meta("reserve"):
				r.call("give", ped)
			else:
				ped.queue_free()
		elif ped.state == Pedestrian.State.STAND and not bool(e["officer"]) and float(e["t"]) > 6.0:
			e["t"] = 0.0
			ped.go_to(NavPoints.random_point_near(_map, ped.global_position, 30.0, 70.0), 1.4)


## Gleich viele Leute wie vorher: Für jede Figur des Ereignisses geht ein ferner Passant außer Sicht in den Vorrat des Passanten-Managers
## und taucht später woanders wieder auf (alle 0,5 s höchstens einer).
func _swap_out() -> void:
	if _owed <= 0 or game.peds.lod == null or not game.peds.lod.pooling:
		return
	for ped_v in game.peds.peds:             # erst prüfen, dann als Pedestrian lesen (freigegebene Figuren)
		if not is_instance_valid(ped_v):
			continue
		var ped: Pedestrian = ped_v
		if ped.state != Pedestrian.State.WANDER or not sys.can_take(ped):
			continue
		if ped.global_position.distance_to(game.player_pos()) < 45.0 and (ped.global_position.distance_to(game.player_pos()) < 22.0 or sys.in_view(ped.global_position + Vector3(0, 1, 0))):
			continue
		var rec: Dictionary = ped.get_meta("pool_rec", {})
		if not rec.is_empty() and game.peds.pool_ped(ped):
			rec["pos"] = NavPoints.random_point_near(_map, game.player_pos(), ActorBalance.POOL_IN + 5.0, ActorBalance.CROWD_RADIUS)
			_owed -= 1
		return


func _on_hit(d: Dictionary) -> void:
	if now.is_empty():
		return
	var i: int = (now["cast"] as Array).find(d.get("target"))
	if i >= 0 and bool(now["def"]["cast"][i].get("run", false)):
		now["caught"] = true                       # umgehauen: jetzt läuft er nicht mehr weg


# ------------------------------------------------------------------------------------------------ Eingreifen

func hint_of(index: int) -> String:
	if now.is_empty() or float(now["busy"]) > 0.0 or bool(now["after"]):
		return ""
	var d: Dictionary = now["def"]
	if d.has("talk") and not (d["talk"] as Array).has(index):
		return ""
	if bool(d["cast"][index].get("down", false)):
		return "E  Nachsehen"
	return "E  Festhalten" if bool(d["cast"][index].get("run", false)) else "E  Eingreifen"


func open(index: int) -> void:
	if hint_of(index) == "":
		return
	var d: Dictionary = now["def"]
	var ped := _ped(index)
	if bool(d["cast"][index].get("run", false)) and ped != null and ped.on_feet():
		ped.stand_still(false)
		ped.stand_yaw = ped.yaw_to(game.player_pos())
	var box := DealUi.vbox(8)
	box.add_child(Glass.label(String(d.get("title", now["def"]["cast"][index]["name"])), 24))
	if d.has("ask"):
		box.add_child(DealUi.text(String(d["ask"]), 15, 390.0, Glass.DIM, 3))
	for c: Dictionary in d["choices"]:
		var btn: Button = game.menus.button(String(c["text"]), func() -> void:
			game.menus.close()
			choose(c))
		btn.disabled = not affordable(c)
		box.add_child(btn)
	box.add_child(game.menus.button("Weitergehen", game.menus.close))
	game.menus.open_custom("feel_event", box, 430.0)


func affordable(c: Dictionary) -> bool:
	var need: Dictionary = c.get("need", {})
	return GameState.clean >= float(need.get("clean", 0.0)) and GameState.dirty >= float(need.get("dirty", 0.0)) and GameState.total_grams() >= int(need.get("grams", 0))


func choose(c: Dictionary) -> void:
	if now.is_empty():
		return
	now["outcome"] = String(c["text"])
	now["after"] = true                            # du hast entschieden: der Lauf der Dinge ohne dich fällt weg
	now["line"] = 99
	_do(c["do"])


func _do(list: Array) -> void:
	for a: Array in list:
		if now.is_empty():
			return
		var ped := _ped(int(a[1])) if a.size() > 1 and (a[1] is int) else null
		var pos: Vector3 = game.player_pos()
		match String(a[0]):
			"say":
				_say(int(a[1]), String(a[2]))
			"dirty":
				GameState.add_dirty(float(a[1]))
			"clean":
				GameState.clean = maxf(GameState.clean + float(a[1]), 0.0)
				GameState.changed.emit()
				Sfx.play("cash", -6.0)
			"grams":
				if int(a[1]) > 0:
					GameState.add_grams(Balance.PRODUCT, int(a[1]))
				else:
					for s: String in GameState.stock:
						if GameState.take_grams(s, -int(a[1])):
							break
			"rep":
				GameState.add_reputation(float(a[1]))
			"crime":
				Events.send("crime", {"kind": String(a[1]), "pos": pos, "severity": 0.5})
			"star":
				var w: Variant = game.systems.get("wanted")
				if w != null:
					w.set_level(1)
					w.set_heat(38.0)
			"fight":
				if ped != null:
					_release(int(a[1]))
					ped.confront(pos, true)
			"run":
				if ped != null:
					_release(int(a[1]))
					ped.panic(pos)
			"go":
				if ped != null:
					_release(int(a[1]))
					_let_go(ped)
			"brawl":
				_brawl(ped, _ped(int(a[2])))
			"rescue":
				var w: Variant = game.systems.get("wanted")
				if ped != null and w != null:
					ped.remove_meta("ems_done")
					w.report_injured(ped, 0.5)
					sys.sound_here("phone_photo")
			"busker":
				if _people() != null:
					_people().call("spawn_now", "busker", now["pos"])
			"push":
				_start_push(a[1])
			"taxi":
				if ped != null:
					sys.voice_at("horn_taxi", ped.global_position)
			"chance":
				_do(a[2] if _rng.randf() < float(a[1]) else a[3])
			"end":
				finish(String(now["outcome"]))


## Einer aus der Szene gehört ab jetzt dem Spiel: Kampf, Flucht oder Heimweg zählen nicht mehr als „gestört“.
func _release(i: int) -> void:
	var ped := _ped(i)
	if ped == null:
		return
	if ped.has_meta("interactable"):
		ped.remove_meta("interactable")
	var d: Dictionary = (now["def"] as Dictionary).duplicate(true)
	(d["cast"] as Array)[i]["down"] = true         # wird nicht mehr auf seinen Platz geprüft
	(d["cast"] as Array)[i]["run"] = false
	now["def"] = d
	if not leaving.any(func(e: Dictionary) -> bool: return e["ped"] == ped):
		leaving.append({"ped": ped, "officer": false, "t": 0.0})


func _brawl(a: Pedestrian, b: Pedestrian) -> void:
	if a == null or b == null:
		return
	var dir := (b.global_position - a.global_position).normalized()
	a.play_action(&"Punch_Cross")
	Sfx.play_at("punch", b.global_position + Vector3(0, 1.4, 0))
	_release((now["cast"] as Array).find(b))
	b.start_ragdoll(dir * 2.6 + Vector3(0, 0.8, 0))


# ------------------------------------------------------------------------------------------------ Zustand, Testmenü

func reset_state() -> void:
	if not now.is_empty():
		finish("neu")
	recent.clear()
	_wait = FeelBalance.HAPPEN_FIRST


func collect(add: Callable) -> void:
	for id: String in D:
		add.call("Gefühl", "Ereignis: %s" % id, func() -> String:
			finish("Testmenü")
			var at := _place(D[id])
			if at == Vector3.INF:
				at = NavPoints.closest(_map, game.player_pos() - game.player.global_transform.basis.z * 7.0)
			return "Es passiert was." if start(id, at) else "Geht gerade nicht.")


# ------------------------------------------------------------------------------------------------ Anschieben

## Der Pannenwagen rollt in Schüben ein Stück dorthin, wo mehr Platz ist; am Ende springt der Motor an. Danach läuft `then` weiter.
func _start_push(then: Array) -> void:
	var body: StaticBody3D = null
	for e: Variant in game.world.parked:
		if is_instance_valid(e) and (body == null or (e as Node3D).global_position.distance_to(now["pos"]) < body.global_position.distance_to(now["pos"])):
			body = e
	if body == null or body.global_position.distance_to(now["pos"]) > 4.0:
		_do(then)
		return
	var ahead := _room(body, -body.global_basis.z)
	var back := _room(body, body.global_basis.z)
	var way := -body.global_basis.z * ahead if ahead >= back else body.global_basis.z * back
	_push = {"body": body, "from": body.global_position, "way": way, "t": 0.0, "shove": 0.0, "done": 0.0, "then": then}


## So weit kann der Wagen in Richtung `dir` rollen, ohne etwas zu berühren (Autos, Poller, Leute, der Spieler).
func _room(body: StaticBody3D, dir: Vector3) -> float:
	var cs := body.get_child(0) as CollisionShape3D
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	var form := cs.shape.get_debug_mesh().get_aabb()          # Kasten um den Umriss des geparkten Autos (Auftrag 66)
	box.size = form.size * Vector3(0.94, 0.5, 0.98)
	q.shape = box
	q.transform = cs.global_transform * Transform3D(Basis.IDENTITY, form.get_center() + Vector3(0, 0.12, 0))
	q.motion = dir * (FeelBalance.PUSH_REACH + 0.25)
	q.collision_mask = 0xFFFFFFFF & ~FeelBalance.TOUCH_LAYER
	q.exclude = [body.get_rid()]
	var hit := body.get_world_3d().direct_space_state.cast_motion(q)
	return maxf((hit[0] if hit.size() > 0 else 0.0) * (FeelBalance.PUSH_REACH + 0.25) - 0.25, 0.0)


func _tick_push(delta: float) -> void:
	var v: Variant = _push["body"]
	if not is_instance_valid(v) or not (v as Node3D).is_inside_tree() or now.is_empty():
		_push = {}                                # inzwischen geklaut oder die Szene ist vorbei
		return
	var body := v as StaticBody3D
	_push["t"] = float(_push["t"]) + delta
	_push["shove"] = float(_push["shove"]) - delta
	var k := clampf(float(_push["t"]) / FeelBalance.PUSH_TIME, 0.0, 1.0)
	if float(_push["shove"]) <= 0.0 and k < 0.9:
		_push["shove"] = FeelBalance.PUSH_TIME / 4.0
		game.player.hands.shove()
		Sfx.play("thud", -9.0)
	# vier Schübe: jeder rollt an und wird wieder langsamer
	var part := k * 4.0
	var done := (floorf(part) + smoothstep(0.0, 1.0, part - floorf(part))) / 4.0
	_roll(body, (_push["way"] as Vector3) * (done - float(_push["done"])))
	_push["done"] = done
	if k >= 1.0:
		var then: Array = _push["then"]
		_push = {}
		_engine_start(body.global_position + Vector3(0, 0.6, 0))
		_do(then)


## Verschiebt ein geparktes Auto: Körper und beide Stufen im MultiMesh.
func _roll(body: StaticBody3D, by: Vector3) -> void:
	body.global_position += by
	var info: Dictionary = body.get_meta("parked_car")
	for mmi: MultiMeshInstance3D in info["mmis"]:
		mmi.multimesh.set_instance_transform(int(info["mm_index"]), mmi.global_transform.affine_inverse() * body.global_transform)


func _engine_start(at: Vector3) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = load("res://assets/audio/traffic/engine.wav")
	p.bus = "Effects"
	p.unit_size = 5.0
	p.max_distance = 45.0
	add_child(p)
	p.global_position = at
	p.pitch_scale = 0.4
	if Sfx.enabled:
		p.play()
	var tw := p.create_tween()
	tw.tween_property(p, "pitch_scale", 1.5, 0.5)
	tw.tween_property(p, "pitch_scale", 0.8, 0.7)
	tw.tween_interval(4.0)
	tw.tween_property(p, "volume_db", -40.0, 2.0)
	tw.tween_callback(p.queue_free)
