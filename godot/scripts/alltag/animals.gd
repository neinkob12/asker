class_name AlltagAnimals
extends Node3D
## Tiere der Stadt (Auftrag 69 H, docs/alltag.md, „Tiere“): Hunde an der Leine, Katzen auf Mauern und Autodächern, Ratten nachts an den Tonnen, selten ein
## Fuchs; Spatzen und Möwen in `birds.gd`. Tiere haben keinen Treffkörper: Sie fliehen vor Schuss, Knall, Auto und schnellen Leuten, passieren kann
## ihnen nichts. Sie entstehen und verschwinden nur, wo du nicht hinsiehst.

const B := preload("res://scripts/alltag/alltag_balance.gd")
const D := preload("res://scripts/alltag/animal_data.gd")
const S := Pedestrian.State
const LEASH_PARTS := 9

## Was E am Tier tut
class Touch extends RefCounted:
	var part: AlltagAnimals
	var beast: Dictionary

	func interact_hint(_player: Node) -> String:
		return "E  %s streicheln" % beast["name"] if is_instance_valid(part) and part.may_pet(beast) else ""

	func interact(_player: Node) -> void:
		if is_instance_valid(part):
			part.pet(beast)

var sys: AlltagSystem
var beasts: Array = []
var birds: AlltagBirds
var petted := 0                          # Spielstand
var _grid := {}                          # Zelle 8 m -> [[Lage, Modell], …]
var _ready_kinds := false
var _t := 2.0
var _turn := 0
var _next_dog := 1.0
var _next_cat := 4.0
var _next_rat := 5.0
var _next_fox := 60.0
var _frame := 0
var _on := {}
var _leash: MultiMeshInstance3D


func setup(s: AlltagSystem) -> void:
	sys = s
	var world: Variant = sys.game.get("world")
	if world != null:
		_index(world.placement)
	_leash = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var cy := CylinderMesh.new()
	cy.top_radius = 0.0055
	cy.bottom_radius = 0.0055
	cy.height = 1.0
	cy.radial_segments = 5
	cy.rings = 0
	cy.cap_top = false
	cy.cap_bottom = false
	mm.mesh = cy
	mm.instance_count = LEASH_PARTS * 4
	mm.visible_instance_count = 0
	_leash.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.7
	_leash.material_override = mat
	_leash.custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 100, 4000))
	add_child(_leash)
	birds = AlltagBirds.new()
	birds.name = "Voegel"
	add_child(birds)
	birds.setup(self)
	_on = {
		"weapon_fired": func(d: Dictionary) -> void: scare(d.get("pos", Vector3.ZERO), 24.0 if bool(d.get("silent", false)) else 55.0),
		"vehicle_exploded": func(d: Dictionary) -> void: scare(d.get("pos", Vector3.ZERO), 90.0),
		"vehicle_crashed": func(d: Dictionary) -> void: scare(d.get("pos", sys.player_pos()), 18.0),
		"ball_rolls": func(d: Dictionary) -> void: _ball(d),                # Auftrag 69 F: ein Ball rollt vorbei (System `loses`)
		"horn": func(d: Dictionary) -> void: _horn(d.get("pos", Vector3.ZERO)),
	}
	for ev: String in _on:
		Events.on(ev, _on[ev])


func _exit_tree() -> void:
	for ev: String in _on:
		Events.off(ev, _on[ev])


func _index(pl: Dictionary) -> void:
	for p: Dictionary in pl.get("props", []):
		if p["model"] in D.SNIFF_AT or p["model"] in D.RAT_AT:
			_put(Vector3(float(p["x"]), 0, -float(p["y"])), p["model"])
	for p: Dictionary in pl.get("trees", []):
		_put(Vector3(float(p["x"]), 0, -float(p["y"])), "tree")


func _put(p: Vector3, model: String) -> void:
	var c := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
	if not _grid.has(c):
		_grid[c] = []
	_grid[c].append([p, model])


## Dinge aus der Karte im Umkreis: [[Abstand, Lage, Modell], …]
func things(at: Vector3, reach: float, models: Array) -> Array:
	var out: Array = []
	var c := Vector2i(floori(at.x / 8.0), floori(at.z / 8.0))
	var n := ceili(reach / 8.0)
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			for e: Array in _grid.get(c + Vector2i(x, z), []):
				var d := Vector2(e[0].x - at.x, e[0].z - at.z).length()
				if d < reach and (models.is_empty() or e[1] in models):
					out.append([d, Vector3(e[0].x, at.y, e[0].z), e[1]])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func of(role: String) -> Array:
	return beasts.filter(func(b: Dictionary) -> bool: return b["role"] == role)


static func in_hours(h: float, r: Array) -> bool:
	return h >= float(r[0]) or h < float(r[1]) if float(r[0]) > float(r[1]) else h >= float(r[0]) and h < float(r[1])


# ------------------------------------------------------------------------------------------------ Takt

func tick(delta: float) -> void:
	_ready_kinds = true
	_frame += 1
	birds.tick(delta)
	var pp := sys.player_pos()
	for b: Dictionary in beasts.duplicate():
		_live(b, delta, pp)
	_draw_leashes()
	_t -= delta
	if _t > 0.0 or sys.indoors():
		return
	_t = 0.4
	_turn = (_turn + 1) % 4
	_next_dog -= 0.4
	_next_cat -= 0.4
	_next_rat -= 0.4
	_next_fox -= 0.4
	var lv := AlltagSystem.level()
	var h := sys.hour()
	match _turn:
		0:
			if _next_dog < 0.0 and of("dog").size() < int(D.MAX["dogs"][lv]) and h > 5.5:
				_next_dog = 9.0 if _new_dog() else 2.0
		1:
			if _next_cat < 0.0 and of("cat").size() < int(D.MAX["cats"][lv]) and sys.rain() < 0.25:
				_next_cat = 14.0 if _new_cat() else 1.2
		2:
			if _next_rat < 0.0 and of("rat").is_empty() and int(D.MAX["rats"][lv]) > 0 and in_hours(h, D.RAT_HOURS):
				_next_rat = 40.0 if _new_rats(int(D.MAX["rats"][lv])) else 3.0
		3:
			if _next_fox < 0.0 and of("fox").is_empty() and in_hours(h, D.FOX_HOURS):
				_next_fox = 150.0 if _new_fox() else 8.0


func spawn(kind: String, role: String, pos: Vector3, number: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = number
	var a := AlltagAnimal.new()
	add_child(a)
	var coats: Array = D.COATS[kind]
	a.setup(kind, coats[r.randi() % coats.size()], r.randf_range(0.93, 1.08))
	a.global_position = pos
	var b := {"a": a, "kind": kind, "role": role, "mode": "da", "t": 0.0, "goal": pos, "yaw": r.randf() * TAU, "v": 0.0, "acc": 0.0, "ray": 0.0, "y": pos.y, "slope": 0.0,
		"seed": number, "name": {"cat": "Katze", "fox": "Fuchs", "rat": "Ratte"}.get(role, "Hund"), "path": PackedVector3Array(), "life": 0.0, "body": null, "cd": 0.0, "male": r.randf() < 0.5, "art": r.randf()}
	a.rotation.y = b["yaw"]
	beasts.append(b)
	return b


func _gone(b: Dictionary) -> void:
	beasts.erase(b)
	var o: Variant = b.get("owner")
	if is_instance_valid(o) and (o as Node).has_meta("alltag_hund"):
		(o as Node).remove_meta("alltag_hund")
		sys.let_go(o)
		sys.drop_poser(o)
		var carry: AlltagCarry = sys.part("carry")
		if carry != null:
			carry.has.erase((o as Node).get_instance_id())
	if is_instance_valid(b["a"]):
		(b["a"] as Node).queue_free()


func _live(b: Dictionary, delta: float, pp: Vector3) -> void:
	var a: AlltagAnimal = b["a"]
	b["life"] = float(b["life"]) + delta
	b["cd"] = maxf(float(b["cd"]) - delta, 0.0)
	var away := a.global_position.distance_to(pp)
	a.hidden = away > 3.0 and not sys.seen(a.global_position) or away > 45.0
	match String(b["role"]):
		"dog": _dog(b, delta, away)
		"cat": _cat(b, delta, away)
		"rat": _rat(b, delta, away)
		"fox": _fox(b, delta, away)
	if not beasts.has(b):
		return
	_touchable(b, away)
	# weit weg oder nicht im Bild: seltener rechnen
	b["acc"] = float(b["acc"]) + delta
	var every := 1 if away < 8.0 else (2 if away < 16.0 else 4)
	if (_frame + int(b["seed"])) % every != 0:
		return
	var seen := sys.in_view(a.global_position + Vector3(0, 0.3, 0))
	if seen:
		a.step(minf(float(b["acc"]), 0.1))
	b["acc"] = 0.0


## Laufen: dreht sich zum Ziel, geht vorwärts, nie seitwärts; Höhe und Neigung aus dem Boden
func _walk(b: Dictionary, goal: Vector3, speed: float, delta: float, stop := 0.12) -> bool:
	var a: AlltagAnimal = b["a"]
	var to := goal - a.global_position
	to.y = 0.0
	var d := to.length()
	var there := d < stop
	var want := 0.0 if there else minf(speed, d * 3.5 + 0.15)
	var turn := 0.0
	if not there:
		var diff := wrapf(atan2(to.x, to.z) - float(b["yaw"]), -PI, PI)
		turn = clampf(diff * 6.0, -7.0, 7.0)
		want *= clampf(1.25 - absf(diff) * 0.75, 0.05, 1.0)
	b["v"] = move_toward(float(b["v"]), want, delta * (5.0 + speed * 2.0))
	b["yaw"] = float(b["yaw"]) + turn * delta
	a.turning = turn
	a.speed = float(b["v"])
	var f := Vector3(sin(b["yaw"]), 0, cos(b["yaw"]))
	var p := a.global_position + f * float(b["v"]) * delta
	b["ray"] = float(b["ray"]) - delta
	if float(b["ray"]) <= 0.0 and (float(b["v"]) > 0.05 or float(b["ray"]) < -2.0):
		b["ray"] = 0.12 if float(b["v"]) > 2.0 else 0.2
		var y := sys.ground(p + f * 0.12)
		if not is_nan(y) and absf(y - p.y) < 0.9:
			b["y"] = y
			var y2 := sys.ground(p - f * a.h * 0.6)
			if not is_nan(y2) and absf(y2 - y) < 0.25:
				b["slope"] = atan2(y - y2, a.h * 0.6 + 0.12)
	p.y = lerpf(p.y, float(b["y"]), 1.0 - exp(-12.0 * delta))
	a.global_position = p
	a.rotation = Vector3(-lerpf(-a.rotation.x, float(b["slope"]) * 0.8, 1.0 - exp(-8.0 * delta)), float(b["yaw"]), 0)
	return there


## Entlang des Wegenetzes; true, wenn angekommen
func _travel(b: Dictionary, speed: float, delta: float) -> bool:
	var path: PackedVector3Array = b["path"]
	if path.is_empty():
		return true
	if _walk(b, path[0], speed, delta, 0.35 if path.size() == 1 else 0.7):
		path.remove_at(0)
		b["path"] = path
	return path.is_empty()


func _route(b: Dictionary, to: Vector3) -> bool:
	var from: Vector3 = (b["a"] as Node3D).global_position
	var goal := NavPoints.closest(sys.map(), to)
	b["path"] = NavigationServer3D.map_get_path(sys.map(), from, goal, true, 1)
	return (b["path"] as PackedVector3Array).size() > 1


## Weg vom Schreck, zwei Sekunden Vorsprung
func _flee(b: Dictionary, from: Vector3) -> void:
	var a: AlltagAnimal = b["a"]
	var dir := a.global_position - from
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3(sin(b["yaw"]), 0, cos(b["yaw"]))
	b["mode"] = "flucht"
	b["t"] = 0.0
	a.rest()
	a.ears = -1.0
	a.tail_up = -0.4
	for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
		if _route(b, a.global_position + dir.rotated(Vector3.UP, turn) * 20.0):
			var p: PackedVector3Array = b["path"]
			if (p[mini(1, p.size() - 1)] - a.global_position).normalized().dot((from - a.global_position).normalized()) < 0.5:
				return


func _look_at(b: Dictionary, p: Vector3, strength := 1.0) -> void:
	var a: AlltagAnimal = b["a"]
	var to := a.global_transform.affine_inverse() * p
	a.look = Vector2(clampf(atan2(to.x, to.z), -1.1, 1.1), clampf(-atan2(to.y - a.h * 1.1, Vector2(to.x, to.z).length()), -0.8, 0.6)) * strength if to.z > -a.h * 2.0 else Vector2.ZERO


# ------------------------------------------------------------------------------------------------ Anfassen

func _player_calm() -> bool:
	var p: Node = sys.game.player
	return sys.on_foot() and not bool(p.get("weapon_drawn")) and not bool(p.get("melee_drawn")) and (p.get("velocity") as Vector3).length() < 2.6


func may_pet(b: Dictionary) -> bool:
	if not beasts.has(b) or not _player_calm() or b["mode"] in ["flucht", "angst", "gestreichelt"]:
		return false
	return b["role"] == "dog" and (float(b["art"]) < 0.8 or b["mode"] == "treu") or b["role"] == "cat"


## Der Griffkörper ist nur da, wenn du ruhig davorstehst: sonst hält ein Tier nichts und niemanden auf.
func _touchable(b: Dictionary, away: float) -> void:
	var want: bool = away < 2.3 and b["role"] in ["dog", "cat"] and _player_calm()
	var body: Variant = b["body"]
	var a: AlltagAnimal = b["a"]
	if want and body == null:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.34 * a.h + 0.08, maxf(a.h * 0.9, 0.3), a.h * float(a.spec["l"]) + 0.2)
		cs.shape = box
		cs.position.y = box.size.y * 0.62
		sb.add_child(cs)
		sb.collision_layer = 8
		sb.collision_mask = 0
		var t := Touch.new()
		t.part = self
		t.beast = b
		sb.set_meta("interactable", t)
		add_child(sb)
		sb.add_collision_exception_with(sys.game.player)
		b["body"] = sb
	elif not want and body != null:
		(body as Node).queue_free()
		b["body"] = null
	if b["body"] != null:
		(b["body"] as Node3D).global_transform = Transform3D(Basis(Vector3.UP, float(b["yaw"])), a.global_position)


func pet(b: Dictionary) -> void:
	var a: AlltagAnimal = b["a"]
	petted += 1
	sys.count("petted")
	Events.send("alltag_petted", {"animal": b["kind"]})
	b["before"] = b["mode"] if b["mode"] != "gestreichelt" else b.get("before", "da")
	b["mode"] = "gestreichelt"
	b["t"] = 0.0
	a.ears = -0.35
	if b["role"] == "cat":
		sys.sound("schnurren", a.global_position + Vector3(0, 0.2, 0), 0.0)
	else:
		sys.sound("hecheln", a.global_position + Vector3(0, 0.4, 0), -6.0)
		var o: Variant = b.get("owner")
		if sys.alive(o) and b["before"] != "treu":
			_owner_stop(b, true)
			sys.say(o, _lines(D.OWNER_PET, b), 12.0, true)


func _petting(b: Dictionary, delta: float) -> bool:
	var a: AlltagAnimal = b["a"]
	if b["mode"] != "gestreichelt":
		return false
	b["t"] = float(b["t"]) + delta
	_walk(b, a.global_position, 0.0, delta)
	_look_at(b, sys.player_pos() + Vector3(0, 1.2, 0), 0.8)
	a.look += Vector2(sin(a.time * 3.0) * 0.18, 0.1 * sin(a.time * 2.0))
	if b["role"] == "dog":
		a.wag = 1.0
		a.pant = 1.0
		a.tail_up = 0.5
		a.sit = 1.0 if float(b["art"]) < 0.35 else 0.0
	else:
		a.tail_up = 0.8
	if float(b["t"]) > (3.4 if b["role"] == "dog" else 5.0):
		a.rest()
		a.pant = 0.0
		a.wag = 0.35
		a.ears = 0.0
		b["mode"] = b["before"] if b["before"] in ["treu", "da"] else "da"
		b["t"] = 0.0
		b["act"] = {}
		_owner_stop(b, false)
	return true


# ------------------------------------------------------------------------------------------------ Hund

func _lines(list: Array, b: Dictionary) -> Array:
	return list.map(func(s: String) -> String: return s % b["name"] if s.contains("%s") else s)


func _new_dog() -> bool:
	for e: Array in sys.near(sys.player_pos(), 44.0):
		var ped: Pedestrian = e[1]
		if float(e[0]) < 13.0 or not sys.is_free(ped) or ped.phone_mode or ped.walk_call or (float(e[0]) < 34.0 and sys.in_view(ped.global_position + Vector3(0, 1, 0))):
			continue
		if hash([int(ped.look.get("seed", 1)), "hund"]) % 100 > 45 or String(ped.look.get("outfit", "civil")) != "civil":
			continue
		return not dog_for(ped).is_empty()
	return false


## Diese Figur geht ab jetzt mit einem Hund spazieren
func dog_for(ped: Pedestrian, kind := "") -> Dictionary:
	var carry: AlltagCarry = sys.part("carry")
	if carry != null:
		carry.strip(ped)
		carry.has[ped.get_instance_id()] = {"ped": ped, "items": [], "state": ped.state}
	var number := hash([int(ped.look.get("seed", 1)), "wuff"])
	var pick := posmod(number, 135) / 10.0
	var spec: Array = D.DOGS[0]
	for d: Array in D.DOGS:
		if kind == d[0]:
			spec = d
			break
		pick -= float(d[1])
		if pick < 0.0 and kind == "":
			spec = d
			break
	ped.phone_mode = false
	if ped.phone_prop != null:
		ped.phone_prop.visible = false
	ped.set_meta("alltag", "hund")
	ped.set_meta("feel", "alltag")
	ped.set_meta("keep_live", true)
	ped.set_meta("alltag_hund", true)
	var f := Basis(Vector3.UP, ped.look_yaw)
	var at := ped.global_position + f * Vector3(0.5 if ped.main_right else -0.5, 0, 0.35)
	var b := spawn(spec[0], "dog", at, number)
	b["owner"] = ped
	b["name"] = D.NAMES[posmod(number >> 3, D.NAMES.size())]
	b["voice"] = spec[2]
	b["pitch"] = float(spec[3]) * lerpf(0.95, 1.06, float(b["art"]))
	b["next"] = sys.rng.randf_range(3.0, 9.0)
	b["act"] = {}
	b["leash"] = true
	b["yaw"] = ped.look_yaw
	b["color"] = [Color(0.45, 0.06, 0.07), Color(0.05, 0.16, 0.28), Color(0.12, 0.10, 0.09), Color(0.08, 0.26, 0.20)][posmod(number, 4)]
	return b


func bark(b: Dictionary, times := 2) -> void:
	b["barks"] = times
	b["bark_t"] = 0.0


func _barking(b: Dictionary, delta: float) -> void:
	var a: AlltagAnimal = b["a"]
	if int(b.get("barks", 0)) <= 0:
		return
	b["bark_t"] = float(b["bark_t"]) - delta
	a.jaw = 1.0 if float(b["bark_t"]) > 0.22 else 0.0
	if float(b["bark_t"]) <= 0.0:
		b["barks"] = int(b["barks"]) - 1
		b["bark_t"] = 0.42
		a.jaw = 1.0
		sys.count("barks")
		sys.sound("bellen_" + String(b.get("voice", "mittel")), a.nose(), 1.0, float(b.get("pitch", 1.0)))
		if int(b["barks"]) <= 0:
			a.jaw = 0.0


func _owner_stop(b: Dictionary, on: bool) -> void:
	var o: Variant = b.get("owner")
	if not sys.alive(o) or String((o as Node).get_meta("alltag", "")) != "hund":
		return
	var ped := o as Pedestrian
	if on:
		if ped.state in [S.WANDER, S.PAUSE, S.STAND]:
			sys.hold_still(ped)
			ped.stand_yaw = ped.yaw_to((b["a"] as Node3D).global_position)
	elif ped.state == S.STAND and ped.act == "alltag":
		ped.act_time = 0.1
		ped.stand_timer = 0.1


func _dog(b: Dictionary, delta: float, away: float) -> void:
	var a: AlltagAnimal = b["a"]
	var v: Variant = b.get("owner")
	var whole := is_instance_valid(v) and not (v as Node).is_queued_for_deletion() and (v as Node).is_inside_tree()
	if away > 58.0 or (not whole and not sys.in_view(a.global_position)):
		_gone(b)
		return
	b["t"] = float(b["t"]) + delta
	if b["mode"] in ["da", "angst"] and whole:                     # was macht der Mensch?
		var o := v as Pedestrian
		if o.dead or o.state in [S.RAGDOLL, S.KO] or not o.has_meta("alltag_hund"):
			b["mode"] = "treu"
			b["leash"] = false
			b["t"] = 0.0
			a.rest()
	_barking(b, delta)
	if _petting(b, delta):
		return
	if not whole or b["mode"] == "flucht":
		a.wag = 0.0
		if _travel(b, 4.5, delta):
			_walk(b, a.global_position, 0.0, delta)
			a.sit = 1.0
		return
	var ped := v as Pedestrian
	var f := Basis(Vector3.UP, ped.look_yaw)
	if b["mode"] == "treu":
		_loyal(b, ped, delta)
		return
	if ped.state == S.FLEE:                                       # rennt mit
		b["act"] = {}
		a.rest()
		a.ears = -0.6
		_walk(b, ped.global_position + f * Vector3(0.6, 0, 0.9), maxf(ped.speed_now + 1.0, 4.0), delta)
		return
	var ap := sys.poser(ped)
	if b["leash"] and ap != null:
		ap.set_arm("main", "leine")
	if b["mode"] == "angst":
		a.crouch = 1.0
		a.ears = -1.0
		a.tail_up = -1.0
		a.wag = 0.0
		_walk(b, ped.global_position - f * Vector3(0, 0, 0.55), 1.6, delta, 0.25)
		if float(b["t"]) > 1.6 and float(b["cd"]) <= 0.0:
			b["cd"] = 3.0
			sys.sound("winseln_" + String(b["voice"]), a.nose(), -4.0, b["pitch"])
		if float(b["t"]) > 7.0:
			b["mode"] = "da"
			a.rest()
			a.ears = 0.0
			a.tail_up = 0.0
		return
	var act: Dictionary = b["act"]
	if not act.is_empty():
		_dog_act(b, act, ped, delta)
		return
	# bei Fuß, die Nase etwas voraus; steht der Mensch, setzt er sich irgendwann
	var side := 0.52 if ped.main_right else -0.52
	var goal := ped.global_position + f * Vector3(side, 0, 0.75)
	if (_frame + int(b["seed"])) % 12 == 0:
		var q := PhysicsRayQueryParameters3D.create(ped.global_position + Vector3(0, 0.4, 0), goal + Vector3(0, 0.4, 0), 1 | 4)
		b["block"] = not sys.game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if bool(b.get("block", false)):
		goal = ped.global_position - f * Vector3(0, 0, 0.6)
	var still := ped.speed_now < 0.15 and a.global_position.distance_to(goal) < 0.6
	if still:
		_walk(b, a.global_position, 0.0, delta)
		b["idle"] = float(b.get("idle", 0.0)) + delta
		a.sit = 1.0 if float(b["idle"]) > 2.2 else 0.0
	else:
		b["idle"] = 0.0
		a.sit = 0.0
		_walk(b, goal, clampf(ped.speed_now * 1.35 + a.global_position.distance_to(goal) * 0.7, 0.6, 5.0), delta, 0.18)
	a.wag = 0.25
	a.tail_up = 0.25
	_notice_player(b, ped, delta)
	b["next"] = float(b["next"]) - delta
	if float(b["next"]) < 0.0:
		b["next"] = sys.rng.randf_range(9.0, 20.0)
		_dog_choose(b, ped)


func _notice_player(b: Dictionary, ped: Pedestrian, _delta: float) -> void:
	var a: AlltagAnimal = b["a"]
	var pp := sys.player_pos()
	var d := a.global_position.distance_to(pp)
	if d > 4.5 or not sys.on_foot():
		a.look = Vector2.ZERO
		a.ears = 0.0
		return
	_look_at(b, pp + Vector3(0, 1.3, 0), 0.8)
	var fast: bool = (sys.game.player.velocity as Vector3).length() > 3.6 or bool(sys.game.player.weapon_drawn)
	var art := float(b["art"])
	if art < 0.62:                                                # freundlich
		a.wag = 0.9
		a.ears = 0.8
	elif art > 0.85:                                              # ängstlich
		a.ears = -0.8
		a.tail_up = -0.6
	if (fast and art > 0.25 or art > 0.62 and art < 0.85 and d < 2.8) and float(b["cd"]) <= 0.0:
		b["cd"] = 11.0
		bark(b, 3 if fast else 2)
		if sys.rng.randf() < 0.6:
			sys.say(ped, _lines(D.OWNER_BARK, b), 9.0)


func _dog_choose(b: Dictionary, ped: Pedestrian) -> void:
	var a: AlltagAnimal = b["a"]
	if not ped.state in [S.WANDER, S.PAUSE, S.STAND] or not ped.cross.is_empty():
		return
	for o: Dictionary in of("dog"):                               # zwei Hunde begrüßen sich
		if o != b and o["mode"] == "da" and (o["act"] as Dictionary).is_empty() and (o["a"] as Node3D).global_position.distance_to(a.global_position) < 4.0:
			for p: Array in [[b, o], [o, b]]:
				p[0]["act"] = {"key": "hallo", "t": 0.0, "mate": p[1]}
				_owner_stop(p[0], true)
			sys.count("greet")
			return
	var near := things(a.global_position, 3.4, [])
	if not near.is_empty():
		var at: Vector3 = near[0][1]
		var dir := (a.global_position - at)
		dir.y = 0.0
		b["act"] = {"key": "riechen", "t": 0.0, "at": at, "stand": at + dir.normalized() * (0.32 + a.h * 0.75), "mark": sys.rng.randf() < 0.6, "thing": near[0][2]}
	else:
		b["act"] = {"key": "kratzen" if sys.rng.randf() < 0.35 else "boden", "t": 0.0, "at": a.global_position + Vector3(sin(b["yaw"]), 0, cos(b["yaw"])) * 0.5}
	_owner_stop(b, true)


## Ein Ball rollt vorbei: Wer nicht gerade etwas Wichtigeres tut, will ihn haben. Ängstliche weichen aus.
func _ball(d: Dictionary) -> void:
	var ball: Variant = d.get("ball")
	if not is_instance_valid(ball) or not (d.get("pos") is Vector3):
		return
	for b: Dictionary in of("dog"):
		var a: AlltagAnimal = b["a"]
		if b["mode"] != "da" or float(b.get("ball_cd", 0.0)) > float(b["t"]) or not sys.alive(b.get("owner")):
			continue
		if String((b["act"] as Dictionary).get("key", "boden")) not in ["boden", "kratzen"] or a.global_position.distance_to(d["pos"]) > 8.0:
			continue
		var ped := b["owner"] as Pedestrian
		if not ped.state in [S.WANDER, S.PAUSE, S.STAND] or not ped.cross.is_empty():
			continue
		a.rest()
		b["act"] = {"key": "ball", "t": 0.0, "ball": (ball as Node).get_instance_id(), "slow": 0.0}
		b["ball_cd"] = float(b["t"]) + 14.0
		sys.count("balls")
		_owner_stop(b, true)
		if float(b["art"]) < 0.85:
			bark(b, 2)
			sys.say(ped, _lines(["Lass den Ball, %s!", "Der ist nicht für dich, %s.", "Bälle machen %s verrückt."], b), 9.0)


func _dog_act(b: Dictionary, act: Dictionary, ped: Pedestrian, delta: float) -> void:
	var a: AlltagAnimal = b["a"]
	act["t"] = float(act["t"]) + delta
	var t := float(act["t"])
	var over := false
	if a.global_position.distance_to(ped.global_position) > 2.6 and ped.velocity.length() > 0.4:      # der Mensch geht weiter: hinterher
		act["key"] = "ab"
		over = true
	match String(act["key"]):
		"boden":
			a.sniff = 1.0
			_walk(b, a.global_position + (Vector3(act["at"]) - a.global_position) * 0.6, 0.35, delta)
			_snuffle(b)
			over = t > 3.2
		"kratzen":
			_walk(b, a.global_position, 0.0, delta)
			a.sit = 1.0
			a.scratch = 1.0 if t > 0.8 and t < 3.0 else 0.0
			over = t > 3.6
		"ball":
			var ball := instance_from_id(int(act["ball"])) as RigidBody3D
			if ball == null or ball.is_queued_for_deletion():
				over = true
			else:
				var at := ball.global_position
				_look_at(b, at)
				if float(b["art"]) >= 0.85:                      # ängstlich: hinter den Menschen, Ohren an
					a.ears = -0.9
					a.crouch = 0.6
					_walk(b, ped.global_position + (ped.global_position - at).normalized() * 0.8, 1.8, delta, 0.25)
					over = t > 3.5
				else:
					a.ears = 0.9
					a.tail_up = 0.7
					a.wag = 1.0
					var off := at - ped.global_position           # weiter reicht die Leine nicht
					off.y = 0.0
					var goal := ped.global_position + off.limit_length(1.75)
					goal.y = a.global_position.y
					_walk(b, goal, 4.2, delta, 0.2)
					var gap := Vector2(at.x - a.nose().x, at.z - a.nose().z).length()
					if gap < 0.34 and t > float(act.get("nudge", 0.0)):       # mit der Nase angestupst
						act["nudge"] = t + 0.9
						ball.sleeping = false
						ball.linear_velocity = (at - a.global_position).normalized() * 2.6 + Vector3(0, 0.7, 0)
						sys.count("nudged")
						Events.send("dog_ball", {"animal": b["kind"], "pos": at})
					elif gap > 0.9 and int(b.get("barks", 0)) <= 0 and t > float(act.get("again", 2.2)):
						act["again"] = t + 2.4
						bark(b, 1)
					act["slow"] = 0.0 if ball.linear_velocity.length() > 0.4 else float(act["slow"]) + delta
					over = t > 9.0 or at.distance_to(a.global_position) > 9.0 or float(act["slow"]) > 2.5
		"hallo":
			var m: Variant = (act["mate"] as Dictionary)["a"]
			if not is_instance_valid(m):
				over = true
			else:
				var to := (m as Node3D).global_position - a.global_position
				a.wag = 1.0
				a.tail_up = 0.6
				_look_at(b, (m as AlltagAnimal).nose())
				_walk(b, (m as Node3D).global_position - to.normalized() * (a.h + (m as AlltagAnimal).h) * 0.85, 1.0, delta, 0.15)
				if t > 1.0:
					_snuffle(b)
				over = t > 4.5
		"riechen":
			if not act.has("there"):
				if _walk(b, act["stand"], 1.1, delta, 0.14) or t > 4.0:
					act["there"] = t
			else:
				var s := t - float(act["there"])
				var stay := a.global_position
				if s < 2.6:
					a.sniff = 1.0
					var to: Vector3 = Vector3(act["at"]) - stay       # Nase zum Pfosten drehen
					var diff := wrapf(atan2(to.x, to.z) - float(b["yaw"]), -PI, PI)
					b["yaw"] = float(b["yaw"]) + clampf(diff * 4.0, -3.0, 3.0) * delta
					a.turning = clampf(diff * 4.0, -3.0, 3.0)
					_still(b, delta)
					_snuffle(b)
				elif bool(act["mark"]) and s < 6.4 and a.global_position.distance_to(ped.global_position) < 5.0:
					a.sniff = 0.0
					if b["male"]:                                    # Flanke zum Pfosten, rechtes Bein hoch
						var to: Vector3 = Vector3(act["at"]) - stay
						var want := atan2(to.x, to.z) + PI * 0.5
						var diff := wrapf(want - float(b["yaw"]), -PI, PI)
						b["yaw"] = float(b["yaw"]) + clampf(diff * 4.0, -3.5, 3.5) * delta
						a.turning = clampf(diff * 4.0, -3.5, 3.5) if s < 3.6 else 0.0
						a.lift = 1.0 if s > 3.5 and s < 5.9 else 0.0
					else:
						a.turning = 0.0
						a.squat = 1.0 if s > 3.0 and s < 5.8 else 0.0
					_still(b, delta)
					if s > 4.2 and not act.has("wet"):
						act["wet"] = true
						sys.count("marked")
						var drops: AlltagDrops = sys.part("drops")
						if drops != null:
							var spot := (Vector3(act["at"]) - stay) * (0.75 if b["male"] else 0.0)
							drops.splat(stay + spot, Color(0.10, 0.085, 0.05, 0.75), 0.26 + a.h * 0.25, 60.0)
				else:
					over = true
	if over:
		a.rest()
		a.turning = 0.0
		b["act"] = {}
		if act["key"] == "riechen" and sys.rng.randf() < 0.35:
			sys.say(ped, _lines(D.OWNER_SNIFF, b), 8.0)
		_owner_stop(b, false)


func _still(b: Dictionary, delta: float) -> void:
	var a: AlltagAnimal = b["a"]
	b["v"] = move_toward(float(b["v"]), 0.0, delta * 6.0)
	a.speed = float(b["v"])
	a.rotation.y = float(b["yaw"])


func _snuffle(b: Dictionary) -> void:
	if float(b["cd"]) <= 0.0:
		b["cd"] = 1.3
		sys.sound("schnueffeln", (b["a"] as AlltagAnimal).nose(), -7.0, float(b.get("pitch", 1.0)))


## Der Mensch liegt: Der Hund bleibt bei ihm, stupst ihn an, winselt, legt sich daneben
func _loyal(b: Dictionary, ped: Pedestrian, delta: float) -> void:
	var a: AlltagAnimal = b["a"]
	var t := float(b["t"])
	if not ped.dead and ped.state in [S.WANDER, S.PAUSE, S.STAND, S.ORDER] and t > 2.0:
		b["mode"] = "da"                                           # steht wieder: weiter spazieren
		b["leash"] = true
		a.rest()
		a.wag = 1.0
		for m: Array in [["alltag", "hund"], ["feel", "alltag"], ["keep_live", true], ["alltag_hund", true]]:
			ped.set_meta(m[0], m[1])
		return
	if not b.has("beside"):
		var dir := a.global_position - ped.global_position
		dir.y = 0.0
		b["beside"] = ped.global_position + dir.normalized() * 0.75
		sys.count("loyal")
	if t < 1.2:
		a.ears = -1.0
		_walk(b, b["beside"], 0.6, delta)
	elif _walk(b, b["beside"], 2.6, delta, 0.2) or t > 9.0:
		var to := ped.global_position - a.global_position
		var diff := wrapf(atan2(to.x, to.z) - float(b["yaw"]), -PI, PI)
		b["yaw"] = float(b["yaw"]) + clampf(diff * 3.0, -2.5, 2.5) * delta
		_still(b, delta)
		a.ears = -0.5
		a.tail_up = -0.3
		var c := fmod(t, 16.0)
		a.sniff = 1.0 if c > 3.0 and c < 5.5 else 0.0
		a.sit = 1.0 if c >= 5.5 and c < 11.0 and t < 40.0 else 0.0
		a.lie = 1.0 if c >= 11.0 or t >= 40.0 and a.sniff < 0.5 else 0.0
		if a.sit > 0.5:
			_look_at(b, sys.player_pos() + Vector3(0, 1.4, 0))
		else:
			a.look = Vector2.ZERO
	if float(b["cd"]) <= 0.0:
		b["cd"] = sys.rng.randf_range(4.0, 8.0)
		sys.sound("winseln_" + String(b["voice"]), a.nose(), -2.0, b["pitch"])


func _draw_leashes() -> void:
	var mm := _leash.multimesh
	var n := 0
	for b: Dictionary in beasts:
		if b["role"] != "dog" or not bool(b["leash"]) or n >= LEASH_PARTS * 4 or not sys.alive(b.get("owner")):
			continue
		var ped := b["owner"] as Pedestrian
		var a: AlltagAnimal = b["a"]
		if ped.cam_dist > 30.0 or a.hidden or ped.skeleton == null:
			continue
		var bone := ped.skeleton.find_bone("DEF-hand.R" if ped.main_right else "DEF-hand.L")
		if bone < 0:
			continue
		var ap: AlltagPose = sys.poser(ped)
		ap.keep_grip = true
		var in_hand: Variant = ap.grips.get("R" if ped.main_right else "L")
		var hand := ped.skeleton.global_transform * ((in_hand as Vector3) if in_hand != null else ped.skeleton.get_bone_global_pose(bone) * Vector3(0, 0.07, 0.01))
		var col := a.collar()
		var d := hand.distance_to(col)
		var sag := sqrt(maxf(1.75 * 1.75 - d * d, 0.0)) * 0.36
		var last := hand
		for i in LEASH_PARTS:
			var k := (i + 1.0) / LEASH_PARTS
			var p := hand.lerp(col, k) - Vector3(0, sag * 4.0 * k * (1.0 - k) * (0.6 + 0.8 * k), 0)
			p.y = maxf(p.y, a.global_position.y + 0.012)
			var y := p - last
			var long := maxf(y.length(), 0.001)
			var x := y.cross(Vector3.FORWARD if absf(y.z) < long * 0.9 else Vector3.RIGHT).normalized()
			mm.set_instance_transform(n, Transform3D(Basis(x, y, x.cross(y / long)), (p + last) * 0.5))
			mm.set_instance_color(n, b["color"])
			last = p
			n += 1
	mm.visible_instance_count = n


# ------------------------------------------------------------------------------------------------ Katze

func _new_cat() -> bool:
	var pp := sys.player_pos()
	var ang := sys.rng.randf() * TAU
	var p := NavPoints.closest(sys.map(), pp + Vector3(cos(ang), 0, sin(ang)) * sys.rng.randf_range(12.0, 32.0))
	if p.distance_to(pp) < 10.0:
		return false
	var space: PhysicsDirectSpaceState3D = sys.game.get_world_3d().direct_space_state
	for i in 7:
		var a2 := i * TAU / 7.0 + ang
		var at := p + Vector3(cos(a2), 0, sin(a2)) * sys.rng.randf_range(0.9, 2.6)
		var top := _flat(space, at, p.y)
		if is_nan(top):
			continue
		var ok := true
		for o: Vector3 in [Vector3(0.13, 0, 0), Vector3(-0.13, 0, 0), Vector3(0, 0, 0.13), Vector3(0, 0, -0.13)]:
			var y := _flat(space, at + o, p.y)
			ok = ok and not is_nan(y) and absf(y - top) < 0.03
		var spot := Vector3(at.x, top, at.z)
		if ok and not (sys.in_view(spot) and spot.distance_to(pp) < 26.0):
			cat_at(spot, atan2(p.x - at.x, p.z - at.z))
			return true
	var from := sys.rng.randi()
	for i in mini(Seats.list.size(), 160):                       # sonst eine freie Bank in der Nähe: je Versuch ein Viertel aller Plätze (0,25 ms)
		var s: Dictionary = Seats.list[(from + i) % Seats.list.size()]
		var at: Vector3 = s["pos"]
		var d := at.distance_to(pp)
		if not bool(s["taken"]) and d > 11.0 and d < 34.0 and not (sys.in_view(at) and d < 24.0):
			var front: Vector3 = s["front"]
			cat_at(Vector3(at.x, at.y if at.y > pp.y - 0.4 + Seats.SEAT_TOP * 0.5 else at.y + Seats.SEAT_TOP, at.z), atan2(front.x, front.z))
			return true
	return false


## Ebene Oberkante zwischen Knie- und Brusthöhe (Mauer, Kasten, Autodach), sonst NAN
func _flat(space: PhysicsDirectSpaceState3D, at: Vector3, floor_y: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, floor_y + 2.3, at.z), Vector3(at.x, floor_y + 0.4, at.z), 1 | 4 | 16 | 32)
	q.hit_from_inside = true
	var hit := space.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.97:
		return NAN
	var c: Object = hit["collider"]
	if c is RigidBody3D and not (c as RigidBody3D).freeze or c is VehicleBody3D or c is CharacterBody3D:
		return NAN
	var y := (hit["position"] as Vector3).y
	return y if y < floor_y + 1.65 else NAN


func cat_at(pos: Vector3, yaw: float) -> Dictionary:
	var b := spawn("katze", "cat", pos, int(sys.rng.randi() % 100000))
	b["yaw"] = yaw
	b["a"].rotation.y = yaw
	b["pose"] = "sitz"
	b["next"] = 4.0
	b["height"] = pos.y
	return b


func _cat(b: Dictionary, delta: float, away: float) -> void:
	var a: AlltagAnimal = b["a"]
	b["t"] = float(b["t"]) + delta
	if away > 48.0 and not sys.in_view(a.global_position):
		_gone(b)
		return
	if _petting(b, delta):
		return
	if b["mode"] == "flucht":
		if not b.has("landed"):                                    # Sprung hinunter
			b["landed"] = false
			b["leap"] = 0.0
			b["from"] = a.global_position
			var path: PackedVector3Array = b["path"]
			var dir := ((path[1] if path.size() > 1 else a.global_position + Vector3.BACK) - a.global_position)
			dir.y = 0.0
			b["to"] = a.global_position + dir.normalized() * 1.5
			b["to"].y = path[0].y if not path.is_empty() else float(b["y"])
			b["yaw"] = atan2(dir.x, dir.z)
		if not bool(b["landed"]):
			b["leap"] = minf(float(b["leap"]) + delta / 0.42, 1.0)
			var k := float(b["leap"])
			a.global_position = (b["from"] as Vector3).lerp(b["to"], k) + Vector3(0, sin(k * PI) * 0.22, 0)
			a.rotation = Vector3(lerpf(-0.3, 0.45, k), b["yaw"], 0)
			a.speed = 5.0
			if k >= 1.0:
				b["landed"] = true
				b["y"] = a.global_position.y
				a.rotation.x = 0.0
			return
		if _travel(b, 5.2, delta) or float(b["t"]) > 9.0:
			if not sys.in_view(a.global_position) or away > 24.0 or float(b["t"]) > 14.0:
				_gone(b)
			else:
				_walk(b, a.global_position, 0.0, delta)
		return
	_still(b, delta)
	var sp: float = (sys.game.player.velocity as Vector3).length()
	if sys.on_foot() and (away < 3.6 and sp > 2.4 or away < 1.4 and sp > 1.8):
		if sys.rng.randf() < 0.5:
			sys.sound("fauchen", a.nose(), -2.0)
		_flee(b, sys.player_pos())
		sys.count("cat_fled")
		return
	b["next"] = float(b["next"]) - delta
	if float(b["next"]) < 0.0:
		b["next"] = sys.rng.randf_range(5.0, 12.0)
		b["pose"] = ["sitz", "liegt", "putzt", "sitz"][sys.rng.randi() % 4]
		if away < 9.0 and sys.rng.randf() < 0.45:
			sys.sound("miau", a.nose(), -3.0, lerpf(0.9, 1.15, float(b["art"])))
			a.jaw = 0.7
			b["miau"] = 0.45
	if b.has("miau"):
		b["miau"] = float(b["miau"]) - delta
		if float(b["miau"]) < 0.0:
			a.jaw = 0.0
			b.erase("miau")
	a.sit = 0.0 if b["pose"] == "liegt" else 1.0
	a.lie = 1.0 if b["pose"] == "liegt" else 0.0
	a.scratch = 1.0 if b["pose"] == "putzt" and float(b["next"]) > 2.0 else 0.0
	a.ears = 0.7 if away < 7.0 else 0.0
	a.wag = 0.0
	a.tail_up = 0.12 * sin(a.time * 0.8)
	if away < 9.0 and sys.on_foot():
		_look_at(b, sys.player_pos() + Vector3(0, 1.5, 0))
	else:
		a.look = Vector2(sin(a.time * 0.23 + float(b["art"]) * 9.0) * 0.8, 0.05)


# ------------------------------------------------------------------------------------------------ Ratten und Fuchs

func _new_rats(most: int) -> bool:
	var pp := sys.player_pos()
	var near := things(pp, 26.0, D.RAT_AT)
	near.shuffle()
	for e: Array in near:
		if float(e[0]) < 11.0 or sys.in_view(e[1]) and float(e[0]) < 20.0:
			continue
		var y := sys.ground(Vector3(e[1].x + 0.6, pp.y, e[1].z + 0.6))
		if is_nan(y) or absf(y - pp.y) > 2.0:
			continue
		rats_at(Vector3(e[1].x, y, e[1].z), most)
		return true
	return false


func rats_at(at: Vector3, many: int) -> void:
	for i in many:
		var ang := sys.rng.randf() * TAU
		var b := spawn("ratte", "rat", at + Vector3(cos(ang), 0, sin(ang)) * 0.7, int(sys.rng.randi() % 100000))
		b["home"] = at
		b["next"] = sys.rng.randf_range(0.2, 2.0)
		b["y"] = at.y


func _rat(b: Dictionary, delta: float, away: float) -> void:
	var a: AlltagAnimal = b["a"]
	b["t"] = float(b["t"]) + delta
	if away > 40.0 or (not in_hours(sys.hour(), D.RAT_HOURS) and b["mode"] != "flucht" and not b.has("cheat")):
		_gone(b)
		return
	if b["mode"] == "flucht":
		if _travel(b, 3.4, delta) or float(b["t"]) > 5.0:
			_gone(b)
		return
	var loud: float = (sys.game.player.velocity as Vector3).length()
	if away < 2.2 + minf(loud, 5.0) * 0.8:
		sys.sound("quieken", a.global_position, -5.0, sys.rng.randf_range(0.95, 1.2))
		sys.count("rat_fled")
		_flee(b, sys.player_pos())
		return
	b["next"] = float(b["next"]) - delta
	if float(b["next"]) < 0.0:                                   # huschen, erstarren, schnüffeln
		b["next"] = sys.rng.randf_range(0.8, 3.6)
		var ang := sys.rng.randf() * TAU
		b["goal"] = (b["home"] as Vector3) + Vector3(cos(ang), 0, sin(ang)) * sys.rng.randf_range(0.55, 2.2)
	var there := _walk(b, b["goal"], 1.9, delta, 0.08)
	a.sniff = 1.0 if there and fmod(a.time, 2.0) > 0.7 else 0.0
	a.sit = 1.0 if there and fmod(a.time + float(b["art"]) * 7.0, 7.0) > 5.4 else 0.0
	a.wag = 0.1


func _new_fox() -> bool:
	var pp := sys.player_pos()
	for i in 6:
		var ang := sys.rng.randf() * TAU
		var p := NavPoints.closest(sys.map(), pp + Vector3(cos(ang), 0, sin(ang)) * sys.rng.randf_range(26.0, 40.0))
		if sys.in_view(p) or p.distance_to(pp) < 20.0 or things(p, 14.0, ["tree"]).size() < 3:
			continue
		fox_at(p)
		return true
	return false


func fox_at(p: Vector3) -> Dictionary:
	var b := spawn("fuchs", "fox", p, int(sys.rng.randi() % 100000))
	var side := (sys.player_pos() - p).cross(Vector3.UP).normalized() * (12.0 if sys.rng.randf() < 0.5 else -12.0)
	_route(b, sys.player_pos() + side)
	return b


func _fox(b: Dictionary, delta: float, away: float) -> void:
	var a: AlltagAnimal = b["a"]
	b["t"] = float(b["t"]) + delta
	if (away > 46.0 or float(b["life"]) > 80.0) and not sys.in_view(a.global_position):
		_gone(b)
		return
	match String(b["mode"]):
		"da":
			a.tail_up = 0.0
			a.sniff = 1.0 if fmod(a.time, 9.0) > 7.2 else 0.0
			if away < 13.0:                                        # sieht dich, bleibt stehen
				b["mode"] = "schaut"
				b["t"] = 0.0
				a.sniff = 0.0
				sys.count("fox_seen")
			elif _travel(b, 2.1 if a.sniff < 0.5 else 0.7, delta):
				_route(b, a.global_position + Vector3(sys.rng.randf_range(-1, 1), 0, sys.rng.randf_range(-1, 1)) * 25.0)
		"schaut":
			_walk(b, a.global_position, 0.0, delta)
			_look_at(b, sys.player_pos() + Vector3(0, 1.5, 0))
			a.ears = 1.0
			if float(b["t"]) > 3.2 or away < 6.0:
				_flee(b, sys.player_pos())
		"flucht":
			if _travel(b, 6.0, delta):
				b["mode"] = "da"
				_flee(b, sys.player_pos())
			if float(b["t"]) > 20.0:
				_gone(b)


# ------------------------------------------------------------------------------------------------ Schreck

func scare(pos: Vector3, reach: float) -> void:
	birds.scare(pos, reach)
	for b: Dictionary in beasts.duplicate():
		if (b["a"] as Node3D).global_position.distance_to(pos) > reach:
			continue
		if b["role"] == "dog":
			if b["mode"] != "treu":
				b["mode"] = "angst"
				b["act"] = {}
				b["t"] = 0.0
				(b["a"] as AlltagAnimal).rest()
				_owner_stop(b, false)
		elif b["mode"] != "flucht":
			_flee(b, pos)


func _horn(pos: Vector3) -> void:
	birds.scare(pos, 8.0)
	for b: Dictionary in beasts.duplicate():
		var d := (b["a"] as Node3D).global_position.distance_to(pos)
		if b["role"] == "dog" and d < 16.0 and float(b["cd"]) <= 0.0 and b["mode"] == "da" and float(b["art"]) > 0.3:
			b["cd"] = 8.0
			bark(b, 3)
		elif b["role"] in ["cat", "rat", "fox"] and d < 9.0 and b["mode"] != "flucht":
			_flee(b, pos)


func clear() -> void:
	for b: Dictionary in beasts.duplicate():
		if b["body"] != null:
			(b["body"] as Node).queue_free()
		_gone(b)
	birds.clear()


func save() -> Dictionary:
	return {"petted": petted}


func load_state(d: Dictionary) -> void:
	petted = int(d.get("petted", 0))


func cheats(add: Callable, _place: Callable) -> void:
	for d: Array in D.DOGS:
		var k: String = d[0]
		add.call("Alltag: Tiere", "Nächste Person führt einen Hund aus: " + k.capitalize(), func() -> String:
			if not _ready_kinds:
				return "Die Tiere laden noch."
			for e: Array in sys.near(sys.player_pos(), 30.0):
				if sys.is_free(e[1]) and float(e[0]) > 2.5:
					var b := dog_for(e[1], k)
					return "%s ist da. E: streicheln." % b["name"]
			return "Niemand frei in der Nähe.")
	var ahead := func(m: float) -> Vector3:
		var cam := get_viewport().get_camera_3d()
		var f := -cam.global_basis.z
		return sys.player_pos() + Vector3(f.x, 0, f.z).normalized() * m
	add.call("Alltag: Tiere", "Katze setzt sich vor dich", func() -> String:
		if _ready_kinds:
			cat_at(ahead.call(2.6), sys.rng.randf() * TAU)
		return "Langsam hingehen, sonst ist sie weg.")
	add.call("Alltag: Tiere", "Ratten", func() -> String:
		if _ready_kinds:
			rats_at(ahead.call(6.0), 3)
			for b: Dictionary in of("rat"):
				b["cheat"] = true
		return "Drei Stück. Nicht näher kommen.")
	add.call("Alltag: Tiere", "Fuchs", func() -> String:
		if _ready_kinds:
			fox_at(NavPoints.closest(sys.map(), ahead.call(18.0)))
		return "Da vorn läuft er.")
	birds.cheats(add)
