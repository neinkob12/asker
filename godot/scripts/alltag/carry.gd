class_name AlltagCarry
extends Node
## Gibt Leuten in der Nähe ihre Dinge (Zeilen in `CarryData.KINDS`) und nimmt sie wieder weg, wenn sie weit weg sind. Wer was hat, steht fest
## aus Figur und Tag: Wer um die Ecke geht und wiederkommt, trägt dasselbe. Flieht oder stürzt jemand, fällt es herunter.

const B := preload("res://scripts/alltag/alltag_balance.gd")
const S := Pedestrian.State
const DOWN := [S.RAGDOLL, S.STAGGER, S.KO, S.DEAD, S.FIGHT, S.THREAT]

var sys: AlltagSystem
var has := {}                            # Kennung der Figur -> {ped, items: [Dictionary], state}
var forced := ""                         # Testmenü: alle bekommen dieses Ding
var _t := 0.0


func setup(s: AlltagSystem) -> void:
	sys = s
	AlltagModels.warm()


## Was diese Figur heute dabei hat (Namen aus `CarryData.KINDS`), fest aus ihrem Seed
func roll(ped: Pedestrian) -> Array:
	var look := ped.look
	var out: Array = []
	if forced != "":
		return [forced]
	var r := RandomNumberGenerator.new()
	r.seed = hash([int(look.get("seed", 1)), GameState.day, 69])
	var age := 2 if bool(look.get("old", false)) else clampi(int(look.get("age", 1)), 0, 1)
	var walk := String(ped.motion.clips.get("walk", ""))
	var handless := false
	for h: String in MocapStyle.HANDS_FREE:
		handless = handless or walk.ends_with(h)
	var carry := String(look.get("carry", ""))
	if carry == "coffee":
		return ["kaffee"]
	var pool: Array = []
	var sum := 0.0
	var hr := sys.hour()
	var wet := sys.rain() > 0.15
	for key: String in CarryData.KINDS:
		var k: Dictionary = CarryData.KINDS[key]
		var body: bool = k["hold"] in CarryData.HANDLESS
		if handless and not body or carry == "shopping" and not key in ["einkauf_papier", "einkauf_plastik", "jutebeutel", "orangen"]:
			continue
		if k.has("sex") and k["sex"] != look.get("sex", "m") or k.has("age") and not age in (k["age"] as Array):
			continue
		if k.has("hours") and (hr < float(k["hours"][0]) or hr > float(k["hours"][1])) or wet and int(k.get("rain", 1)) == 0:
			continue
		if k["hold"] == "back" and String(look.get("bag", "")) != "" or k["hold"] == "head" and String(look.get("hat", "")) != "":
			continue
		if ped.walk_call and k["hand"] in ["main", "both"] or wet and k["hand"] in ["main", "both"]:
			continue
		if k["hand"] == "off" and String(look.get("bag", "")) == "satchel" and k["hold"] == "arm":
			continue
		sum += float(k["w"])
		pool.append([key, sum])
	if pool.is_empty() or carry == "" and r.randf() < float(CarryData.EMPTY[age]):
		return out
	var x := r.randf() * sum
	for e: Array in pool:
		if x < float(e[1]):
			out.append(e[0])
			break
	return out


func give(ped: Pedestrian, key: String) -> Dictionary:
	var k: Dictionary = CarryData.KINDS[key]
	var id := ped.get_instance_id()
	if not has.has(id):
		has[id] = {"ped": ped, "items": []}
	var r := RandomNumberGenerator.new()
	r.seed = hash([int(ped.look.get("seed", 1)), key])
	var model := String(k["model"][r.randi() % (k["model"] as Array).size()])
	var tint := Color(0, 0, 0, 0)
	if k.has("tint"):
		tint = (k["tint"] as Array)[r.randi() % (k["tint"] as Array).size()]
	var node := AlltagModels.make(model, tint, B.ITEM_REACH)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k.has("shadow") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ped.skeleton.add_child(node)
	var ap := sys.poser(ped)
	var hand := String(k["hand"])
	if key == "kaffee" and not ped.walk_call and String(ped.look.get("carry", "")) == "coffee":
		hand = "main"
	var it := {"node": node, "kind": key, "model": model, "hold": k["hold"], "pose": k.get("pose", ""), "tint": tint,
			"side": hand if hand in ["both", ""] else ap.side_of(hand), "swing": k.get("swing", 1.0), "yaw": PI * 0.5 + r.randf_range(-0.3, 0.3)}
	_fit(it, k)
	ap.items.append(it)
	(has[id]["items"] as Array).append(it)
	var life := ped.figure_life
	for old: String in ["bag_prop", "cup_prop"]:              # die einfachen Klötze der Figur braucht es dann nicht mehr
		if life != null and life.get(old) != null:
			(life.get(old) as Node).queue_free()
			life.set(old, null)
	return it


## Wie das Modell in der Hand liegt: gerechnet aus seinen Maßen
func _fit(it: Dictionary, k: Dictionary) -> void:
	var box := AlltagModels.box(it["model"])
	var mid := box.get_center()
	match String(it["hold"]):
		"level":
			it["off"] = Vector3(-mid.x, -(box.position.y + box.size.y * 0.45), -mid.z)
			match String(it["kind"]):
				"blumen":
					it["turn"] = Basis(Vector3.RIGHT, 0.35)
					it["off"] = Vector3(-mid.x, -(box.position.y + box.size.y * 0.24), -mid.z)
				"eis":
					it["off"] = Vector3(-mid.x, -(box.position.y + box.size.y * 0.35), -mid.z)
				"brezel":
					it["turn"] = Basis(Vector3.RIGHT, PI * 0.5) if box.size.y < box.size.z else Basis.IDENTITY
					it["off"] = -mid + Vector3(0, 0, -box.size.z * 0.4)
				"doener":
					it["turn"] = Basis(Vector3.BACK, PI * 0.5) if box.size.x > box.size.y else Basis.IDENTITY
					it["off"] = -mid + Vector3(box.size.x * 0.12, 0, 0)
				"pizza":
					it["off"] = Vector3(-mid.x, -box.position.y + 0.03, -mid.z + 0.10)
				"paket":
					it["off"] = Vector3(-mid.x, -mid.y + 0.02, -mid.z + 0.07)
		"roll":
			it["grip_h"] = box.end.y - 0.02
			it["grip_z"] = float(k.get("grip_z", box.position.z + 0.04))
		"back":
			it["off"] = Vector3(0, 0.02, -0.135)
		"head":
			it["off"] = {"narrenkappe": Vector3(0, 0.162, -0.008), "rote_nase": Vector3(0, 0.088, 0.120)}.get(it["kind"], Vector3(0, 0.112, 0.008))
			# die Köpfe der realistischen Leute (Auftrag 68, Marke `leute` am Skelett) sitzen anders am Knochen: gemessen an 40 Personen
			it["off_neu"] = {"narrenkappe": Vector3(0, 0.112, -0.004), "rote_nase": Vector3(0, 0.034, 0.133)}.get(it["kind"], Vector3(0, 0.062, 0.008))


func items_of(ped: Pedestrian) -> Array:
	return (has.get(ped.get_instance_id(), {}) as Dictionary).get("items", [])


func item_of(ped: Pedestrian, kinds: Array) -> Dictionary:
	for it: Dictionary in items_of(ped):
		if it["kind"] in kinds:
			return it
	return {}


## Ding ganz wegnehmen (gegessen, weggeworfen, verschenkt)
func remove(ped: Pedestrian, it: Dictionary) -> void:
	var ap := sys.poser(ped, false)
	if ap != null:
		ap.items.erase(it)
	items_of(ped).erase(it)
	if is_instance_valid(it.get("node")):
		(it["node"] as Node).queue_free()


## Fallen lassen: Das Ding (oder sein Inhalt) landet auf der Straße. `dir` = Stoßrichtung. Gibt die gefallenen Dinge zurück.
func let_fall(ped: Pedestrian, it: Dictionary, dir := Vector3.ZERO, by := "") -> Array:
	var drops: AlltagDrops = sys.part("drops")
	var node: Node3D = it["node"]
	var k: Dictionary = CarryData.KINDS.get(it["kind"], {})
	if drops == null or not is_instance_valid(node) or not node.is_inside_tree():
		remove(ped, it)
		return []
	var out: Array = []
	var xf := node.global_transform
	var id := ped.get_instance_id()
	var push := Vector3(dir.x, 0, dir.z).limit_length(2.4)
	if k.has("spill"):
		var i := 0
		for row: Array in k["spill"]:
			for n in int(row[1]):
				var at := xf.origin + Vector3(sys.rng.randf_range(-0.09, 0.09), -0.18 - 0.05 * (i % 3), sys.rng.randf_range(-0.09, 0.09))
				var a := sys.rng.randf() * TAU
				var v := push * sys.rng.randf_range(0.4, 1.0) + Vector3(cos(a), 0.4, sin(a)) * sys.rng.randf_range(0.3, 1.1)
				var d := drops.drop(String(row[0]), Transform3D(Basis(Vector3.UP, a), at), v, id)
				if not d.is_empty():
					out.append(d)
				i += 1
	if not k.has("keep"):
		var d := drops.drop(String(k.get("break", it["model"])) if k.has("spill") else String(it["model"]), xf, push * 0.6 + Vector3(0, 0.3, 0), id, it["tint"])
		if not d.is_empty() and it["kind"] != "eis":
			out.append(d)
		remove(ped, it)
	sys.sound("tuete" if it["hold"] in ["hang", "arm"] else "papier", xf.origin, -2.0)
	sys.count("dropped")
	Events.send("alltag_dropped", {"ped": ped, "kind": it["kind"], "pos": xf.origin, "by": by})
	return out


var _odd := false
var _roll_pos := Vector3.ZERO
var _roll_amt := 0.0


func tick(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = B.EQUIP_TICK
		_look_around()
	_odd = not _odd
	if _odd:                                                 # jedes zweite Bild reicht
		if sys.audio != null:
			sys.audio.loop("rollen", _roll_pos, _roll_amt, -7.0)
		return
	var roll_pos := Vector3.ZERO
	var roll_amt := 0.0
	var ear := sys.player_pos()
	for id: int in has.keys():
		var h: Dictionary = has[id]
		var v: Variant = h["ped"]
		if not is_instance_valid(v) or (v as Node).is_queued_for_deletion():
			has.erase(id)
			continue
		var ped := v as Pedestrian
		var st := ped.state
		if st != h.get("state", -1):
			_state_changed(ped, h, st)
			h["state"] = st
		for it: Dictionary in h["items"]:
			if it["hold"] in ["roll", "push"]:
				var amt := clampf(float(it.get("speed", 0.0)) / 1.5, 0.0, 1.0) * clampf(1.0 - ped.global_position.distance_to(ear) / 14.0, 0.0, 1.0)
				if amt > roll_amt:
					roll_amt = amt
					roll_pos = (it["node"] as Node3D).global_position
			elif it.get("knock", false):
				it["knock"] = false
				if ped.cam_dist < 13.0:
					sys.sound("stock", it["tip"], -9.0)
			if it["side"] == ("R" if ped.main_right else "L"):       # der Schirm braucht die Haupthand
				(it["node"] as Node3D).visible = String(ped.layers.arm_want["main"]) != "umbrella"
	_roll_pos = roll_pos
	_roll_amt = roll_amt
	if sys.audio != null:
		sys.audio.loop("rollen", roll_pos, roll_amt, -7.0)


func _state_changed(ped: Pedestrian, h: Dictionary, st: int) -> void:
	var items: Array = (h["items"] as Array).duplicate()
	if st in DOWN:
		for it: Dictionary in items:
			if not it["hold"] in CarryData.HANDLESS:
				let_fall(ped, it, ped.velocity + ped.stagger_vel * 0.4, "sturz")
	elif st == S.FLEE:
		for it: Dictionary in items:
			var heavy: bool = it["hold"] in ["push", "roll"] or it["side"] == "both"
			if not it["hold"] in CarryData.HANDLESS and (heavy or sys.rng.randf() < 0.45):
				let_fall(ped, it, ped.velocity, "flucht")
	elif st == S.SIT:
		for it: Dictionary in items:
			if it["hold"] in ["hang", "roll", "push", "stick"]:       # neben die Bank gestellt
				var side := Basis(Vector3.UP, ped.look_yaw) * Vector3(-0.42 if it["side"] == "R" else 0.42, 0, 0.12)
				var hang: bool = it["hold"] in ["hang", "stick"]
				it["at"] = Transform3D(Basis(Vector3.UP, ped.look_yaw), ped.global_position + side + Vector3(0, -AlltagModels.box(it["model"]).position.y if hang else 0.0, 0))
	else:
		for it: Dictionary in items:
			it.erase("at")


func _look_around() -> void:
	if sys.indoors():
		return
	var pp := sys.player_pos()
	var cap := int(B.EQUIP_MAX[AlltagSystem.level()])
	for id: int in has.keys():
		var v: Variant = has[id]["ped"]
		if is_instance_valid(v) and (v as Node3D).global_position.distance_to(pp) > B.EQUIP_OUT and not (v as Node).has_meta("alltag"):
			strip(v)
	var fresh := 0
	var live := 0
	for id: int in has:
		if not (has[id]["items"] as Array).is_empty():
			live += 1
	for e: Array in sys.near(pp, B.EQUIP_IN):
		var ped := e[1] as Pedestrian
		if has.has(ped.get_instance_id()):
			continue
		if live >= cap or fresh >= 2:
			return
		if not _may_have(ped):
			continue
		has[ped.get_instance_id()] = {"ped": ped, "items": [], "state": ped.state}
		for key: String in roll(ped):
			give(ped, key)
			live += 1
			fresh += 1


func _may_have(ped: Pedestrian) -> bool:
	return ped.role == "civil" and String(ped.look.get("outfit", "civil")) == "civil" and not ped.has_meta("crew") and not ped.is_in_group("clerks") and not ped.is_in_group("life_people") \
			and not ped.has_meta("feel") and ped.state in [S.WANDER, S.PAUSE, S.STAND, S.ORDER] and ped.climber == null and ped.phone_prop != null


func strip(ped: Pedestrian) -> void:
	for it: Dictionary in items_of(ped).duplicate():
		remove(ped, it)
	has.erase(ped.get_instance_id())
	sys.drop_poser(ped)


func clear() -> void:
	for id: int in has.keys():
		var v: Variant = has[id]["ped"]
		if is_instance_valid(v):
			strip(v)
	has.clear()
	forced = ""


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Alltag", "Alle in der Nähe haben etwas dabei", func() -> String:
		var n := 0
		for e: Array in sys.near(sys.player_pos(), 25.0):
			var ped := e[1] as Pedestrian
			if _may_have(ped) and items_of(ped).is_empty() and n < 12:
				give(ped, CarryData.KINDS.keys()[n * 3 % CarryData.KINDS.size()])
				n += 1
		return "%d Leute haben jetzt etwas in der Hand." % n)
