class_name MoneyRain
extends Node3D
## Geldregen (Auftrag 69): Ein Bündel aus dem Auswahlrad kostet 50 €, geht in der Luft auf und regnet als zehn Fünfer herab. Wer in der Nähe ist,
## lässt alles stehen und sammelt ein. Der Spieler darf mitsammeln (E, `Papers`), der Wind auch.

const B := preload("res://scripts/loses/loses_balance.gd")

var rains := 0
var grabbed := 0
var _sys: Node
var _notes: Array = []                   # PaperSheet
var _keen: Array = []                    # {id, goal: PaperSheet, wait, left}
var _fly := 0                            # Kennung des geworfenen Bündels
var _fly_t := 0.0
var _t := 0.0


func setup(sys: Node) -> void:
	_sys = sys
	var ev := get_node("/root/Events")
	ev.call("on", "thrown", _on_thrown)
	ev.call("on", "wheel_collect", _on_wheel)


func _exit_tree() -> void:
	var ev := get_node("/root/Events")
	ev.call("off", "thrown", _on_thrown)
	ev.call("off", "wheel_collect", _on_wheel)


func _on_wheel(d: Dictionary) -> void:
	if not (d.get("items") is Array) or bool(d.get("in_car", false)):
		return
	var have := float(get_node("/root/GameState").get("dirty"))
	(d["items"] as Array).append({"id": "geldregen", "group": "throw", "name": "Geld werfen", "icon": "cash", "count": "%d €" % B.MONEY_COST, "active": false, "ok": have >= B.MONEY_COST,
			"why": "Dafür brauchst du %d €." % B.MONEY_COST, "text": "Zehn Fünfer in die Luft. Sieh zu, was passiert.", "use": take})


## Ein Bündel in die Hand nehmen (bezahlt wird sofort; legt man es weg, kann man es wieder aufheben).
func take() -> bool:
	var th: Node = _sys.call("throwing")
	if th == null or not bool(get_node("/root/GameState").call("spend_dirty", float(B.MONEY_COST))):
		return false
	(th.get("carried") as Array).append("cash")
	var systems: Dictionary = _sys.get("game").get("systems")
	var crime: Variant = systems.get("crime")
	if crime != null and crime.get("armory") != null:
		crime.get("armory").call("holster")
	th.call("_refresh_held")
	return true


func _on_thrown(d: Dictionary) -> void:
	if String(d.get("kind", "")) == "cash" and d.get("body") is Node3D:
		_fly = (d["body"] as Node3D).get_instance_id()
		_fly_t = 0.32


func step(delta: float) -> void:
	if _fly != 0:
		_fly_t -= delta
		var b := instance_from_id(_fly) as RigidBody3D
		if b == null:
			_fly = 0
		elif _fly_t <= 0.0 or b.get_contact_count() > 0:
			_fly = 0
			rain(b.global_position, b.linear_velocity)
			b.queue_free()
	if _notes.is_empty() and _keen.is_empty():
		return
	_t += delta
	if _t < 0.2:
		return
	_t = 0.0
	_notes = _notes.filter(func(s: PaperSheet) -> bool: return s.slot >= 0)
	_collect(0.2)
	if _notes.is_empty():                                # alle weg (eingesteckt, verweht): jeden freigeben, nicht nur vergessen
		for i in range(_keen.size() - 1, -1, -1):
			_let_go(i, instance_from_id(int(_keen[i]["id"])) as Pedestrian)


func rain(at: Vector3, vel: Vector3) -> void:
	var papers: Node = (_sys.get("parts") as Dictionary).get("papers")
	if papers == null:
		return
	rains += 1
	for s: PaperSheet in papers.call("scatter", "schein5", at + Vector3(0, 0.1, 0), vel * 0.3 + Vector3(0, 2.4, 0), B.MONEY_NOTES, 2.6):
		s.value = 5
		s.tag = "geld"
		s.guard = 180.0
		_notes.append(s)
	(_sys.get("audio") as LosesAudio).play_at("paper_big", at, 4.0)
	var near: Array = []
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p := n as Pedestrian
		if p == null or p.role != "civil" or p.dead or p.is_protected() or p.has_meta("feel") or p.has_meta("keep_live") or p.has_meta("interactable"):
			continue
		if not (p.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND]) or p.global_position.distance_to(at) > B.MONEY_RANGE:
			continue
		near.append([p.global_position.distance_to(at), p])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in near.slice(0, B.MONEY_PEOPLE):
		_keen.append({"id": (e[1] as Node).get_instance_id(), "goal": null, "wait": 0.5 + float(e[0]) * 0.06, "left": 25.0, "got": 0})
		(e[1] as Pedestrian).set_meta("geldregen", true)
		(e[1] as Pedestrian).set_meta("feel", "geldregen")      # solange lassen andere Systeme die Finger von ihr
		(e[1] as Pedestrian).set_meta("keep_live", true)
	get_node("/root/Events").call("send", "money_rained", {"pos": at, "amount": B.MONEY_COST, "people": _keen.size()})
	var systems: Variant = _sys.get("game").get("systems")
	var feel: Variant = (systems as Dictionary).get("feel") if systems is Dictionary else null
	if feel != null and not near.is_empty() and bool(feel.call("quiet")):
		feel.call("say", feel.call("name_of", near[0][1]), ["Ist das echt?!", "Leute, da fliegt Geld!", "Alter, Scheine!"][rains % 3], near[0][1])


## Jeder läuft zum nächsten freien Schein, bückt sich, steckt ihn ein, dann zum nächsten. Fliegt einer weg, laufen sie ihm nach.
func _collect(dt: float) -> void:
	var papers: Node = (_sys.get("parts") as Dictionary).get("papers")
	for i in range(_keen.size() - 1, -1, -1):
		var k: Dictionary = _keen[i]
		var p := instance_from_id(int(k["id"])) as Pedestrian
		k["left"] = float(k["left"]) - dt
		if p == null or p.dead or float(k["left"]) <= 0.0 or not (p.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND, Pedestrian.State.ORDER]):
			_let_go(i, p)
			continue
		k["wait"] = float(k["wait"]) - dt
		if float(k["wait"]) > 0.0:
			continue
		var goal: PaperSheet = k["goal"]
		if bool(k.get("down", false)):                      # unten angekommen: einstecken und wieder hoch
			k["down"] = false
			_stoop(p, false)
			k["wait"] = 0.55
			k["goal"] = null
			if goal != null and goal.slot >= 0:
				papers.call("remove", goal)
				grabbed += 1
				k["got"] = int(k["got"]) + 1
			continue
		if goal == null or goal.slot < 0:
			goal = null
			var bd := 400.0
			for s: PaperSheet in _notes:
				var d := s.pos.distance_squared_to(p.global_position)
				if d < bd and not _wanted(s, i):
					bd = d
					goal = s
			k["goal"] = goal
			if goal == null:
				_let_go(i, p)
				continue
		var to := Vector2(goal.pos.x - p.global_position.x, goal.pos.z - p.global_position.z).length()
		if to < 1.1 and goal.pos.y - p.global_position.y < 1.9:
			p.face(p.yaw_to(goal.pos))
			if goal.pos.y - p.global_position.y < 0.5 and _pose(p) != null:
				p.stand_still(false)
				p.stand_timer = 3.0
				p.stand_yaw = p.yaw_to(goal.pos)
				k["down"] = true
				k["wait"] = 0.7
				_stoop(p, true)
				continue
			p.play_action(&"Interact")
			papers.call("remove", goal)
			grabbed += 1
			k["got"] = int(k["got"]) + 1
			k["goal"] = null
			k["wait"] = 0.9
		else:
			p.go_to(Vector3(goal.pos.x, p.global_position.y, goal.pos.z), 3.1)
			k["wait"] = 0.4


## Haltung des Systems `alltag` (Rücken vor, in die Knie, Hand zum Boden); ohne `alltag` greift die Figur nur nach vorn.
func _pose(p: Pedestrian) -> Object:
	var systems: Variant = _sys.get("game").get("systems")
	var daily: Variant = (systems as Dictionary).get("alltag") if systems is Dictionary else null
	return daily.call("poser", p) if daily != null and daily.has_method("poser") else null


func _stoop(p: Pedestrian, down: bool) -> void:
	var ap := _pose(p)
	if ap == null:
		return
	ap.set("rate", 6.0)
	ap.set("bend", 0.85 if down else 0.0)
	ap.set("squat", 0.24 if down else 0.0)
	ap.set("nod", 0.25 if down else 0.0)
	ap.call("set_arm", "main", "boden" if down else "tasche_b")


func _wanted(s: PaperSheet, except: int) -> bool:
	for j in _keen.size():
		if j != except and _keen[j]["goal"] == s:
			return true
	return false


func _let_go(i: int, p: Pedestrian) -> void:
	_keen.remove_at(i)
	if p != null:
		var ap := _pose(p)
		if ap != null:
			ap.call("rest")
		for m in ["geldregen", "feel", "keep_live"]:
			if p.has_meta(m):
				p.remove_meta(m)
		if p.state in [Pedestrian.State.ORDER, Pedestrian.State.STAND] and not p.dead:
			p.state = Pedestrian.State.PAUSE                  # kurz stehen, dann weiter wie alle


func clear() -> void:
	for i in range(_keen.size() - 1, -1, -1):
		_let_go(i, instance_from_id(int(_keen[i]["id"])) as Pedestrian)
	_notes.clear()
	_fly = 0


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Lose Dinge", "Geldregen über dem Platz vor dir", func() -> String:
		var p: Node3D = _sys.get("game").get("player")
		rain(p.global_position + Vector3(0, 2.2, 0) - p.global_transform.basis.z * 4.0, Vector3.ZERO)
		return "Zehn Fünfer, kostenlos")
