extends Node3D
## Auslagen (Auftrag 69, docs/hausleben.md): Was vor dem Laden steht (Aufsteller, Kleiderständer, Obststand, Wühltisch …), wird morgens herausgetragen oder
## herausgerollt und abends wieder hineingeräumt, Stück für Stück. Ab wann es draußen stehen soll, sagt `ShopFront` über `rollgitter.want`, tragen tun es die Leute
## aus `helfer`. Unterwegs ist jedes Stück ein eigenes Netz (`ShopFronts.goods_part`, im Hintergrund geschnitten), steht alles, übernimmt wieder die Ladenfront mit Kollision.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")

var states := {}                         # Kennung -> {key, shop, on, job, pieces, wait, tries, task}
var busy: Array[Dictionary] = []
var stats := {"out": 0, "in": 0, "snapped": 0}
var _sys: HauslebenSystem


func setup(sys: HauslebenSystem) -> void:
	_sys = sys


func clear() -> void:
	for s in busy.duplicate():
		_finish(s)
	states.clear()


func _exit_tree() -> void:
	for s in busy:
		if int(s["task"]) >= 0:
			PoolWait.done(int(s["task"]))


## Soll das feste Bild der Auslage zu sehen sein? `on`: Der Laden ist offen.
func want(e: Dictionary, on: bool) -> bool:
	var key: String = e["key"]
	if on:
		on = _sys.open_at(e["kind_def"], B.GOODS_EARLY * (0.35 + 0.65 * HauslebenSystem.luck(key, 21)))
	if not states.has(key):
		var solid: Array = []
		var it := _fronts(e).item(key)
		if it.get("goods") is Dictionary:
			solid = it["goods"]["solid"]
		states[key] = {"key": key, "shop": e["shop"], "e": e, "on": on, "job": "", "pieces": [], "solid": solid, "wait": 0.0, "tries": 0, "task": -1, "made": [], "hired": false}
	var s: Dictionary = states[key]
	if (s["solid"] as Array).is_empty():
		return on
	if s["on"] != on:
		s["on"] = on
		if s["job"] != "":
			_finish(s)
		elif not _sys.jumped and _far(s) < B.GOODS_SEEN and _whole(e) and _sys.allowed("auslagen"):
			_begin(s)
		else:
			stats["snapped"] += 1
			if not _sys.jumped:
				_tell(s)
	return on and s["job"] == ""


func _fronts(_e: Dictionary) -> ShopFronts:
	return _sys.part("gitter").get("_front").fronts


func _far(s: Dictionary) -> float:
	return (s["e"]["pos"] as Vector3).distance_to(_sys.player_pos())


## Hat noch niemand etwas umgeworfen oder herausgenommen? Sonst bleibt es beim Umschalten.
func _whole(e: Dictionary) -> bool:
	var n: Variant = e["nodes"].get("goods")
	return not (n is Node) or ((n as Node).get_meta("out", []) as Array).is_empty() and ((n as Node).get_meta("taken", []) as Array).is_empty()


func _begin(s: Dictionary) -> void:
	s["job"] = "out" if s["on"] else "in"
	s["wait"] = 0.0
	s["tries"] = 0
	s["hired"] = false
	busy.append(s)
	var fronts := _fronts(s["e"])
	var solid: Array = s["solid"]
	var made: Array = []
	made.resize(solid.size())
	s["made"] = made
	var key: String = s["key"]
	s["task"] = PoolWait.add(func() -> void:
		for i in solid.size():
			var q: Array = solid[i]
			var size := Vector3(q[3], q[4], q[5])
			var turn := Basis(Vector3.UP, float(q[6]))
			var box := (Transform3D(turn, Vector3(q[0], q[1], q[2])) * AABB(-size * 0.5 - Vector3(0.12, 0.2, 0.12), size + Vector3(0.24, 0.5, 0.24)))
			made[i] = fronts.goods_part(key, [box], true) if solid.size() > 1 else fronts.goods_part(key, [], false), "Auslage")


func _build(s: Dictionary) -> void:
	PoolWait.done(int(s["task"]))
	s["task"] = -1
	var it := _fronts(s["e"]).item(s["key"])
	var xf := Transform3D(Basis(Vector3.UP, float(it["yaw"])), Vector3(float(it["x"]), 0.0, float(it["z"])))
	var fresh := _platz_form(s, xf.origin)
	for i in (s["solid"] as Array).size():
		var q: Array = s["solid"][i]
		var size := Vector3(q[3], q[4], q[5])
		var pivot := Node3D.new()
		add_child(pivot)
		var foot := Transform3D(Basis(Vector3.UP, float(q[6])), Vector3(q[0], ShopFronts.FLOOR, q[2]))
		var mi := _fronts(s["e"])._mesh_node(s["made"][i])
		mi.set_instance_shader_parameter("platz_teil", 2.0)
		mi.transform = foot.affine_inverse()
		pivot.add_child(mi)
		if fresh:
			mi.layers = 0
			_dress(pivot, s["key"], q, foot)
		pivot.global_transform = xf * foot
		pivot.visible = s["job"] == "in"
		s["pieces"].append({"node": pivot, "home": xf * foot, "size": size, "push": size.x > 1.0 or size.y > 1.0, "there": s["job"] == "in", "busy": false})
	s["made"] = []


## Zeigt der Vorzeige-Platz (Auftrag 68, `PlatzMoebel`) diese Auslage in neuer Form? Dann wird sie auch so getragen, sonst spränge sie beim Abstellen um.
func _platz_form(s: Dictionary, at: Vector3) -> bool:
	if not PlatzLook.on() or PlatzMoebel.meshes.is_empty() or PlatzMoebel._flat(at) >= PlatzMoebel.REACH:
		return false
	return (s["solid"] as Array).all(func(q: Array) -> bool:
		return PlatzMoebel.stand_mesh(FrontThings.stand_kind(Vector3(q[3], q[4], q[5])), 0) != "")


func _dress(pivot: Node3D, key: String, q: Array, foot: Transform3D) -> void:
	var size := Vector3(q[3], q[4], q[5])
	_platz_mesh(pivot, PlatzMoebel.stand_mesh(FrontThings.stand_kind(size), hash(key)), Transform3D.IDENTITY)
	for c: Dictionary in _fronts({}).crates_of(key):
		var xf: Transform3D = c["xf"]
		if absf(xf.origin.x - float(q[0])) < size.x * 0.5:
			_platz_mesh(pivot, "kiste_" + PlatzMoebel.fruit_of(int(c["variant"])), foot.affine_inverse() * xf)


static func _platz_mesh(pivot: Node3D, what: String, at: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = PlatzMoebel.meshes[what]
	mi.material_override = PlatzMoebel.material()
	mi.transform = at
	pivot.add_child(mi)


# --- Ablauf ----------------------------------------------------------------------------------------------------------------------------------

func pace() -> int:
	return 1 if not busy.is_empty() else 8


func tick(delta: float) -> void:
	for s in busy.duplicate():
		if int(s["task"]) >= 0:
			if WorkerThreadPool.is_task_completed(int(s["task"])):
				_build(s)
			continue
		if _sys.jumped or _far(s) > B.GOODS_SEEN + 20.0:
			_finish(s)
			continue
		var open := (s["pieces"] as Array).filter(func(p: Dictionary) -> bool: return p["there"] != s["on"])
		if open.is_empty():
			stats["out" if s["on"] else "in"] += 1
			_tell(s)
			_finish(s)
			continue
		if s["hired"]:
			continue
		s["wait"] += delta
		var helfer := _sys.part("helfer")
		if helfer != null and fmod(float(s["wait"]), 1.0) < delta and int(s["tries"]) < 3 and helfer.ask("goods", s["shop"], {"steps": _steps.bind(s)}):
			s["hired"] = true
			s["tries"] += 1
		elif float(s["wait"]) > B.GOODS_WAIT:
			_finish(s)


## `boxes`: jedes Stück als [Lage in der Welt, Größe], für alle, die darum herumgehen müssen (`WalkBlocks`).
func _tell(s: Dictionary) -> void:
	var it := _fronts(s["e"]).item(s["key"])
	var xf := Transform3D(Basis(Vector3.UP, float(it["yaw"])), Vector3(float(it["x"]), 0.0, float(it["z"])))
	var boxes: Array = (s["solid"] as Array).map(func(q: Array) -> Array:
		return [xf * Transform3D(Basis(Vector3.UP, float(q[6])), Vector3(q[0], q[1], q[2])), Vector3(q[3], q[4], q[5])])
	Events.send("auslage_geraeumt", {"key": s["key"], "shop": s["shop"], "out": s["on"], "pos": s["e"]["pos"], "boxes": boxes})


func _finish(s: Dictionary) -> void:
	if int(s["task"]) >= 0:
		PoolWait.done(int(s["task"]))
		s["task"] = -1
	s["made"] = []
	busy.erase(s)
	s["job"] = ""
	if s["on"]:
		_sys.part("gitter").get("_front").call("update_all")
		_sys.part("gitter").get("_front").call("finish")
	for p: Dictionary in s["pieces"]:
		if is_instance_valid(p["node"]):
			(p["node"] as Node).queue_free()
	s["pieces"] = []


## Alle Schritte für jemanden, der alles hinaus- bzw. hineinbringt.
func _steps(s: Dictionary) -> Array:
	var helfer := _sys.part("helfer")
	var place: Dictionary = helfer.places.get(s["shop"], {})
	var plan: Dictionary = place["plan"]
	var room := RoomPlan.xf(plan)
	var built := bool(_sys.shops.call("room_ready", s["shop"]))
	var inside := room * RoomPlan.door(plan, -1.6 if built else 0.15)
	var gate := room * RoomPlan.door(plan, -0.2 if built else 0.15)
	var before := room * RoomPlan.door(plan, 1.15)
	var pieces: Array = (s["pieces"] as Array).filter(func(p: Dictionary) -> bool: return p["there"] != s["on"])
	var steps: Array = [["call", func(c: Dictionary) -> void:
		c["follow"] = _carry
		c["lost"] = _lost.bind(s)]]
	for p: Dictionary in pieces:
		var home: Transform3D = p["home"]
		var size: Vector3 = p["size"]
		var n: Vector3 = p.get("side", home.basis.z)        # von hier wird es angefasst
		var along := home.basis.x if not p.has("side") else Vector3.UP.cross(n)
		var side := signf((home.origin - before).dot(along))
		if side == 0.0:
			side = 1.0
		var at: Vector3                                    # hier steht er beim Absetzen bzw. Aufnehmen
		var face: Vector3
		if p["push"]:
			var back := (0.42 + size.x * 0.5) * side
			at = home.origin - along * back if s["on"] else home.origin + along * back
			face = along * (side if s["on"] else -side)
		else:
			at = home.origin + n * (0.34 + size.z * 0.5)
			face = -n
		var rel := (Basis(Vector3.UP, atan2(face.x, face.z)).inverse() * home.basis).orthonormalized()
		p["rel"] = rel
		var corner := before + along * (home.origin - before).dot(along) * 0.15
		corner += n * ((at - corner).dot(n) if p["push"] else 0.0)
		if p.has("side"):                                  # steht frei vor dem Lokal (`tische`): geradewegs hin
			corner = before.lerp(at, 0.5)
		if s["on"]:
			steps += [["go", PackedVector3Array([before, inside]), 1.3], ["call", _pick_up.bind(p, true)],
					["go", PackedVector3Array([gate, before, corner, at]), 0.95], ["face", atan2(face.x, face.z)],
					["tick", _set_down.bind(s, p)]]
		else:
			var round_ := at + n * 0.6 if p["push"] else at
			steps += [["go", PackedVector3Array([before + n * 0.5, round_ + n * 0.3, at]) if not p.has("side") else PackedVector3Array([before, at]), 1.3], ["face", atan2(face.x, face.z)],
					["tick", _lift.bind(p)], ["go", PackedVector3Array([corner, before, gate, inside]), 0.95],
					["call", func(c: Dictionary) -> void:
						_gone(c, p)]]
	steps.append(["call", func(c: Dictionary) -> void:
		c.erase("follow")
		c.erase("lost")
		c["hand"].begin("")])
	return steps


## Wo das Stück hängt, während er es trägt oder schiebt.
func _held(c: Dictionary, p: Dictionary) -> Transform3D:
	var ped: Pedestrian = c["ped"]
	var size: Vector3 = p["size"]
	var body := Transform3D(Basis(Vector3.UP, ped.look_yaw), ped.global_position)
	var off := Vector3(0, 0.0, 0.42 + size.x * 0.5) if p["push"] else Vector3(0, 0.22 + 0.012 * sin(c["hand"].t * 9.0) * minf(ped.speed_now, 1.0), 0.34 + size.z * 0.5)
	return body * Transform3D(p["rel"], off)


func _hands(c: Dictionary, p: Dictionary) -> void:
	var size: Vector3 = p["size"]
	c["hand"].begin("push" if p["push"] else "lift", {"size": size, "y": 0.22 + size.y * 0.12, "z": 0.34 + size.z * 0.5})


func _pick_up(c: Dictionary, p: Dictionary, at_once: bool) -> void:
	if not is_instance_valid(p["node"]):                   # der Umbau wurde inzwischen beendet (Spieler weit weg, Uhr gesprungen)
		return
	c["piece"] = p
	p["busy"] = true
	c["k"] = 1.0 if at_once else 0.0
	(p["node"] as Node3D).visible = true
	_hands(c, p)
	if p["push"] and not is_instance_valid(p.get("sound")):
		p["sound"] = HausTon.loop(p["node"], "auslage_rollen", (p["node"] as Node3D).global_position, -10.0, 22.0)


func _carry(c: Dictionary, _delta: float) -> void:
	if not c.get("piece") is Dictionary:
		return
	var p: Dictionary = c["piece"]
	if not is_instance_valid(p["node"]):
		c["piece"] = null
		return
	(p["node"] as Node3D).global_transform = (p["home"] as Transform3D).interpolate_with(_held(c, p), smoothstep(0.0, 1.0, float(c["k"])))
	if is_instance_valid(p.get("sound")):
		(p["sound"] as AudioStreamPlayer3D).stream_paused = (c["ped"] as Pedestrian).speed_now < 0.2


func _set_down(c: Dictionary, t: float, _delta: float, s: Dictionary, p: Dictionary) -> bool:
	c["k"] = 1.0 - clampf(t / B.GOODS_TURN, 0.0, 1.0)
	if t < B.GOODS_TURN:
		return false
	_place(c, p)
	p["there"] = s["on"]
	return true


func _place(c: Dictionary, p: Dictionary) -> void:
	c["piece"] = null
	c["hand"].begin("")
	p["busy"] = false
	if is_instance_valid(p["node"]):
		(p["node"] as Node3D).global_transform = p["home"]
		HausTon.at(self, "auslage_ab", (p["home"] as Transform3D).origin, -6.0, 26.0)
	if is_instance_valid(p.get("sound")):
		(p["sound"] as Node).queue_free()


func _lift(c: Dictionary, t: float, _delta: float, p: Dictionary) -> bool:
	if not is_instance_valid(p["node"]):
		return true
	if not c.get("piece") is Dictionary:
		_pick_up(c, p, false)
		p["busy"] = true
	c["k"] = clampf(t / B.GOODS_TURN, 0.0, 1.0)
	return t > B.GOODS_TURN


func _gone(c: Dictionary, p: Dictionary) -> void:
	c["piece"] = null
	c["hand"].begin("")
	p["there"] = false
	p["busy"] = false
	if is_instance_valid(p["node"]):
		(p["node"] as Node3D).visible = false
	if is_instance_valid(p.get("sound")):
		(p["sound"] as Node).queue_free()


## Wer die Ware trug, ist weg: Das Stück steht, wo es stand; jemand anders macht weiter.
func _lost(c: Dictionary, s: Dictionary) -> void:
	if c.get("piece") is Dictionary:
		var p: Dictionary = c["piece"]
		if s["on"]:
			p["there"] = false
			p["busy"] = false
			if is_instance_valid(p["node"]):
				(p["node"] as Node3D).visible = false
			if is_instance_valid(p.get("sound")):
				(p["sound"] as Node).queue_free()
		else:
			_place(c, p)
	s["hired"] = false
	s["wait"] = 0.0


func cheats(add: Callable, _place_: Callable) -> void:
	add.call("Hausleben", "Auslage neu herausstellen", func() -> String:
		var best: Dictionary = {}
		for s: Dictionary in states.values():
			if s["on"] and s["job"] == "" and not (s["solid"] as Array).is_empty() and _whole(s["e"]) and (best.is_empty() or _far(s) < _far(best)):
				best = s
		if best.is_empty() or _far(best) > B.GOODS_SEEN:
			return "Hier steht gerade keine Auslage draußen"
		_begin(best)
		_sys.part("gitter").get("_front").call("update_all")
		return "Alles auf Anfang: Gleich kommt die Ware heraus (%d m)" % roundi(_far(best)))
