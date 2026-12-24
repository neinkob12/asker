class_name AlltagNotice
extends Node
## Die Leute merken etwas von dir (Auftrag 69 H): Rempeln mit fallendem Einkauf, gemeinsames Aufheben, Naserümpfen über Dreck und Blut, Zucken bei
## Hupe und Knall, Nässe, Angestarrt- und Verfolgtwerden. Sprüche zu Waffe, Blut und Unfall hat schon `feel/remarks.gd`; hier geht es um Körper.

const B := preload("res://scripts/alltag/alltag_balance.gd")
const S := Pedestrian.State
const ANGRY := ["Pass doch auf, du Blindfisch!", "Sag mal, hast du Tomaten auf den Augen?", "Ey! Meine Einkäufe!", "Kannst du nicht gucken, wo du läufst?"]
const SHY := ["Oh. Entschuldigung.", "Tut mir leid, war meine Schuld.", "Nichts passiert … glaub ich."]
const ALONE := ["Schönen Dank auch. Nicht mal helfen.", "Typisch. Haut einfach ab.", "Na, dann heb ich's halt selbst auf."]
const THANKS := ["Danke, das ist lieb von dir.", "Ach, geht doch. Danke dir.", "Oh, danke. Gibt ja doch noch nette Leute."]
const EGGS := ["Die Eier sind hin. Na ja. Gibt's halt Nudeln."]
const STARE := ["Ist was?", "Kennen wir uns?", "Hab ich was im Gesicht?", "Glotz nicht so."]
const FOLLOW := ["Läufst du mir nach?", "Lass mich in Ruhe, ja?", "Ich ruf gleich jemanden an."]

## Wer sammelt, was ihm gehört: wird als `interactable` an die Person gehängt
class Helper extends RefCounted:
	var part: AlltagNotice
	var id := 0

	func interact_hint(_player: Node) -> String:
		return "E  Beim Aufheben helfen" if is_instance_valid(part) and part.left_for(id) > 0 else ""

	func interact(_player: Node) -> void:
		if is_instance_valid(part):
			part.help(id)

var sys: AlltagSystem
var picking: Array = []                  # {ped, id, helper, step, t, thing, helped, helpers, late}
var filth := 0.0                         # Dreck und Blut an dir, 0 bis 1
var _bump_cd := {}                       # Figur -> bis wann
var _clock := 0.0
var _t := 0.0
var _vel := Vector3.ZERO                 # dein Tempo kurz vor dem Stoß
var _stare := {"id": 0, "t": 0.0}
var _follow := {"id": 0, "t": 0.0}
var _was_wet := false
var _on := {}


func setup(s: AlltagSystem) -> void:
	sys = s
	_on = {
		"player_bloody": func(d: Dictionary) -> void: filth = minf(filth + float(d.get("amount", 0.2)), 1.0),
		"player_washed": func(_d: Dictionary) -> void: filth = 0.0,
		"player_got_up": func(_d: Dictionary) -> void: filth = minf(filth + 0.4, 1.0),
		"player_outfit": func(_d: Dictionary) -> void: filth = 0.0,
		"horn": func(d: Dictionary) -> void: _jolt(d.get("pos", Vector3.ZERO), 11.0, 2, "zucken"),
		"vehicle_crashed": func(d: Dictionary) -> void: _jolt(d.get("pos", sys.player_pos()), 22.0, 3, "zucken"),
		"vehicle_exploded": func(d: Dictionary) -> void: _jolt(d.get("pos", Vector3.ZERO), 70.0, 5, "ohren"),
		"weapon_fired": func(d: Dictionary) -> void: if not bool(d.get("silent", false)): _jolt(d.get("pos", Vector3.ZERO), 45.0, 2, "ohren"),
		"person_splashed": func(d: Dictionary) -> void: _wet(d.get("ped")),
	}
	for ev: String in _on:
		Events.on(ev, _on[ev])


func _exit_tree() -> void:
	for ev: String in _on:
		Events.off(ev, _on[ev])


func _doings() -> AlltagDoings:
	return sys.part("doings")


func tick(delta: float) -> void:
	_clock += delta
	for p: Dictionary in picking.duplicate():
		_pick_up(p, delta)
	if not sys.on_foot() or sys.indoors():
		_vel = Vector3.ZERO
		return
	var v: Vector3 = sys.game.player.velocity
	v.y = 0.0
	_vel = v if v.length() > _vel.length() else _vel.lerp(v, minf(delta * 6.0, 1.0))      # der Stoß selbst bremst dich schon ab
	_t -= delta
	if _vel.length() > B.BUMP_SPEED:
		_bump()
	if _t > 0.0:
		return
	_t = B.NOTICE_TICK
	_look_at_you()
	filth = maxf(filth - B.NOTICE_TICK * 0.004 * (1.0 + 12.0 * sys.rain()), 0.0)
	var wet := sys.rain() > 0.12
	if wet and not _was_wet and _doings() != null:           # die ersten Tropfen
		var n := 0
		for e: Array in sys.near(sys.player_pos(), 24.0):
			if n < 5 and sys.is_free(e[1]) and String((e[1] as Pedestrian).layers.arm_want["main"]) == "" and _doings().start(e[1], "kopfdach" if n % 2 == 0 else "regenhand"):
				n += 1
	_was_wet = wet


# ------------------------------------------------------------------------------------------------ Rempeln

func _bump() -> void:
	var pp := sys.player_pos()
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.dead:
			continue
		var to := ped.global_position - pp
		if absf(to.x) > B.BUMP_REACH or absf(to.z) > B.BUMP_REACH or absf(to.y) > 0.9:
			continue
		to.y = 0.0
		if to.length() > B.BUMP_REACH or to.normalized().dot(_vel.normalized()) < 0.35:
			continue
		if float(_bump_cd.get(ped.get_instance_id(), 0.0)) > _clock or not ped.state in [S.WANDER, S.PAUSE, S.STAND, S.ORDER] or ped.role != "civil" or ped.has_meta("crew"):
			continue
		bump(ped, _vel)
		return


## Du rempelst jemanden an. Ab `BUMP_HARD` fällt alles, darunter nur manchmal etwas.
func bump(ped: Pedestrian, vel: Vector3) -> Array:
	var id := ped.get_instance_id()
	_bump_cd[id] = _clock + B.BUMP_COOLDOWN
	var hard := vel.length() > B.BUMP_HARD
	var dir := vel.normalized()
	sys.count("bumped")
	if _doings() != null:
		_doings().stop(ped)
	var mine := sys.is_free(ped)
	ped.move_and_collide(dir * (0.28 if hard else 0.14))
	sys.sound("schreck_" + String(ped.look.get("sex", "m")), ped.global_position + Vector3(0, 1.5, 0), -5.0)
	var fell: Array = []
	var carry: AlltagCarry = sys.part("carry")
	if carry != null:
		for it: Dictionary in carry.items_of(ped).duplicate():
			if not it["hold"] in CarryData.HANDLESS and not it["hold"] in ["push", "stick"] and (hard or sys.rng.randf() < 0.4):
				fell.append_array(carry.let_fall(ped, it, vel, "rempeln"))
	var drops: AlltagDrops = sys.part("drops")
	var phone := false
	if ped.phone_mode and drops != null and (hard or sys.rng.randf() < 0.5):
		phone = true
		ped.phone_mode = false
		if ped.phone_prop != null:
			ped.phone_prop.visible = false
		fell.append(drops.drop("handy", Transform3D(Basis(Vector3.UP, sys.rng.randf() * TAU), ped.global_position + dir * 0.3 + Vector3(0, 1.25, 0)), vel * 0.4 + Vector3(0, 0.6, 0), id))
	fell = fell.filter(func(d: Dictionary) -> bool: return not d.is_empty())
	if not mine or _doings() == null:
		return fell
	var r := RandomNumberGenerator.new()
	r.seed = hash([int(ped.look.get("seed", 1)), "art"])
	var shy := r.randf() < 0.35 and not hard
	if _doings().start(ped, "gerempelt", [], [ped.global_position, sys.player_pos()]):
		(_doings().active.back() as Dictionary)["then"] = func() -> void: _after_bump(id, shy, phone, fell.size())
	return fell


func _after_bump(id: int, shy: bool, phone: bool, fell: int) -> void:
	var v: Variant = instance_from_id(id)
	if not sys.alive(v) or not sys.is_free(v):
		return
	var ped := v as Pedestrian
	sys.say(ped, SHY if shy else ANGRY, 12.0, true)
	if _doings().start(ped, "entschuldigen" if shy else "schimpfen", [], [ped.global_position, sys.player_pos()]):
		if fell > 0:
			(_doings().active.back() as Dictionary)["then"] = func() -> void: gather(id, phone)


# ------------------------------------------------------------------------------------------------ Aufheben

func left_for(id: int) -> int:
	var drops: AlltagDrops = sys.part("drops")
	return drops.of_owner(id).size() if drops != null else 0


## Die Person sammelt ein, was ihr gehört; wer nett ist und danebensteht, hilft mit
func gather(id: int, phone := false) -> void:
	var v: Variant = instance_from_id(id)
	if not sys.alive(v) or not sys.is_free(v) or left_for(id) == 0:
		return
	var ped := v as Pedestrian
	sys.take(ped, "sammeln")
	var h := Helper.new()
	h.part = self
	h.id = id
	ped.set_meta("interactable", h)
	picking.append({"ped": ped, "id": id, "owner": id, "t": 0.0, "stage": "suche", "thing": {}, "helped": 0, "phone": phone, "life": 0.0, "bag": {}, "seen": sys.player_pos().distance_to(ped.global_position) < 5.0})
	for e: Array in sys.near(ped.global_position, 8.0):
		var o: Pedestrian = e[1]
		if o != ped and sys.is_free(o) and not o.walk_call and hash([int(o.look.get("seed", 1)), "hilft"]) % 100 < 45:
			sys.take(o, "sammeln")
			picking.append({"ped": o, "id": o.get_instance_id(), "owner": id, "t": 0.0, "stage": "suche", "thing": {}, "helped": 0, "phone": false, "life": 0.0, "bag": {}, "seen": false})
			sys.say(o, ["Warten Sie, ich helf Ihnen.", "Moment, da rollt noch eine!"])
			sys.count("bystander")
			return


func _pick_up(p: Dictionary, delta: float) -> void:
	var v: Variant = p["ped"]
	if not sys.alive(v) or not (v as Pedestrian).state in [S.STAND, S.ORDER] or String((v as Node).get_meta("alltag", "")) != "sammeln":
		_done(p, false)
		return
	var ped := v as Pedestrian
	p["t"] = float(p["t"]) + delta
	p["life"] = float(p["life"]) + delta
	var ap := sys.poser(ped)
	var drops: AlltagDrops = sys.part("drops")
	match String(p["stage"]):
		"suche":
			var best := {}
			var bd := 9.0
			for t: Dictionary in drops.of_owner(p["owner"]):
				var d := (t["body"] as Node3D).global_position.distance_to(ped.global_position)
				if d < bd and not t.has("claimed"):
					bd = d
					best = t
			if best.is_empty() or float(p["life"]) > 40.0:
				_finish(p, ped)
				return
			best["claimed"] = true
			p["thing"] = best
			p["stage"] = "hin"
			p["t"] = 0.0
			if bd > 0.75:
				ped.go_to((best["body"] as Node3D).global_position, 1.5)
		"hin":
			var t: Dictionary = p["thing"]
			if not is_instance_valid(t.get("body")) or not drops.things.has(t):
				p["stage"] = "suche"
				return
			var at := (t["body"] as Node3D).global_position
			if ped.state == S.STAND or at.distance_to(ped.global_position) < 0.7:
				sys.hold_still(ped)
				ped.stand_yaw = ped.yaw_to(at)
				p["stage"] = "bueckt"
				p["t"] = 0.0
			elif float(p["t"]) > 8.0:
				t.erase("claimed")
				t["owner"] = 0                                 # zu weit weggerollt
				p["stage"] = "suche"
		"bueckt":
			ap.rate = 6.0
			ap.bend = 0.85
			ap.squat = 0.24
			ap.nod = 0.25
			ap.set_arm("main", "boden")
			if float(p["t"]) > 0.62:
				var t: Dictionary = p["thing"]
				if drops.things.has(t):
					sys.sound("tuete", ped.global_position + Vector3(0, 0.4, 0), -8.0)
					p["got"] = String(t["key"])
					drops.remove(t)
				p["stage"] = "hoch"
				p["t"] = 0.0
		"hoch":
			ap.bend = 0.0
			ap.squat = 0.0
			ap.nod = 0.15
			ap.set_arm("main", "tasche_b")
			if float(p["t"]) > 0.55:
				p["stage"] = "suche"


## Du hilfst: bis zu zwei Dinge je Griff
func help(id: int) -> void:
	var drops: AlltagDrops = sys.part("drops")
	var near := sys.player_pos()
	var list := drops.of_owner(id)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["body"] as Node3D).global_position.distance_to(near) < (b["body"] as Node3D).global_position.distance_to(near))
	for i in mini(2, list.size()):
		drops.remove(list[i])
	if list.is_empty():
		return
	sys.sound("tuete", near + Vector3(0, 0.5, 0), -4.0)
	for p: Dictionary in picking:
		if p["id"] == id:
			p["helped"] = int(p["helped"]) + mini(2, list.size())


func _finish(p: Dictionary, ped: Pedestrian) -> void:
	_done(p, true)
	if p["id"] != p["owner"]:
		sys.say(ped, ["Bitte schön. Schönen Tag noch!", "So, das war alles."])
		return
	var to := [ped.global_position, sys.player_pos()]
	var here := sys.player_pos().distance_to(ped.global_position) < 6.0
	if int(p["helped"]) > 0:
		sys.count("helped")
		Events.send("alltag_helped", {"ped": ped, "count": p["helped"]})
		sys.say(ped, THANKS if sys.rng.randf() < 0.75 else EGGS, 12.0, true)
		_doings().start(ped, "danke", [], to)
	elif p["phone"]:
		_doings().start(ped, "handy_schau", [], to)
	elif bool(p["seen"]) and not here:
		sys.say(ped, ALONE, 20.0)


func _done(p: Dictionary, _ok: bool) -> void:
	picking.erase(p)
	var t: Dictionary = p["thing"]
	t.erase("claimed")
	var v: Variant = p["ped"]
	if not is_instance_valid(v):
		return
	if (v as Node).get_meta("interactable", null) is Helper:
		(v as Node).remove_meta("interactable")
	if String((v as Node).get_meta("alltag", "")) == "sammeln":
		sys.let_go(v)


# ------------------------------------------------------------------------------------------------ Dreck, Starren, Verfolgen

func _look_at_you() -> void:
	var pp := sys.player_pos()
	var cam := get_viewport().get_camera_3d()
	if cam == null or _doings() == null:
		return
	var look := -cam.global_basis.z
	look.y = 0.0
	look = look.normalized()
	var stared := 0
	var ahead := 0
	for e: Array in sys.near(pp, 9.0):
		var ped: Pedestrian = e[1]
		if not sys.is_free(ped):
			continue
		var to := ped.global_position - pp
		to.y = 0.0
		var d := to.length()
		var id := ped.get_instance_id()
		if filth > 0.3 and d < 4.5 and _facing(ped).dot(-to.normalized()) > 0.4 and float(_bump_cd.get(id, 0.0)) < _clock:
			_bump_cd[id] = _clock + 30.0
			if _doings().start(ped, "nasezu"):
				sys.count("disgust")
				ped.velocity += to.cross(Vector3.UP).normalized() * 0.8
				if sys.rng.randf() < 0.4:
					sys.say(ped, ["Boah. Dusch dich mal.", "Alles in Ordnung bei dir? Du siehst schlimm aus.", "Igitt."])
			continue
		if d < 3.2 and look.dot(to.normalized()) > 0.985 and stared == 0:
			stared = id
		if ped.speed_now > 0.6 and look.dot(to.normalized()) > 0.94 and _facing(ped).dot(look) > 0.75 and _vel.length() > 0.6 and ahead == 0:
			ahead = id
	if _watch(_stare, stared, 5.0):
		_react(stared, STARE, "istwas", "stared")
	if _watch(_follow, ahead, 13.0):
		_react(ahead, FOLLOW, "istwas", "followed")


func _facing(ped: Pedestrian) -> Vector3:
	return Basis(Vector3.UP, ped.look_yaw) * Vector3.BACK


func _watch(w: Dictionary, id: int, need: float) -> bool:
	if id == 0 or id != int(w["id"]):
		w["id"] = id
		w["t"] = 0.0
		return false
	w["t"] = float(w["t"]) + B.NOTICE_TICK
	if float(w["t"]) < need:
		return false
	w["t"] = -40.0
	return true


func _react(id: int, lines: Array, key: String, what: String) -> void:
	var v: Variant = instance_from_id(id)
	if sys.alive(v) and _doings().start(v, key, [], [(v as Node3D).global_position, sys.player_pos()]):
		sys.count(what)
		sys.say(v, lines, 12.0, true)


## Knall oder Hupe: die Nächsten zucken, halten sich die Ohren zu
func _jolt(pos: Vector3, reach: float, many: int, key: String) -> void:
	if _doings() == null or sys.indoors() or pos.distance_to(sys.player_pos()) > 90.0:
		return
	var n := 0
	for e: Array in sys.near(pos, reach):
		if n >= many:
			return
		if sys.is_free(e[1]) and not _doings().busy(e[1]) and float(_bump_cd.get((e[1] as Object).get_instance_id(), 0.0)) < _clock:
			_bump_cd[(e[1] as Object).get_instance_id()] = _clock + 6.0
			if _doings().start(e[1], key, [], [(e[1] as Node3D).global_position, pos]):
				n += 1


func _wet(v: Variant) -> void:
	if sys.alive(v) and sys.is_free(v) and _doings() != null:
		_doings().start(v, "nass", [], [(v as Node3D).global_position, sys.player_pos()])


func clear() -> void:
	for p: Dictionary in picking.duplicate():
		_done(p, false)
	_bump_cd.clear()
	filth = 0.0


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Alltag", "Den Nächsten anrempeln", func() -> String:
		var carry: AlltagCarry = sys.part("carry")
		for e: Array in sys.near(sys.player_pos(), 20.0):
			if sys.is_free(e[1]):
				if carry != null and carry.items_of(e[1]).is_empty():
					carry.give(e[1], "einkauf_papier")
				bump(e[1], ((e[1] as Node3D).global_position - sys.player_pos()).normalized() * 5.0)
				return "Schau, wie die Orangen rollen. E an der Person: beim Aufheben helfen."
		return "Niemand in der Nähe.")
	add.call("Alltag", "Dreckig sein", func() -> String:
		filth = 1.0
		return "Die Leute rümpfen jetzt die Nase. Waschen hilft.")
