extends Node3D
## Tische und Stühle vor den Lokalen (Auftrag 69, docs/hausleben.md): Kurz vor Ladenschluss trägt sie jemand hinein, zur Öffnung wieder hinaus, Stück für Stück mit den Leuten
## und Schritten von `auslagen`. Die Sonnenschirme klappen zu und bleiben stehen. Sitzt noch ein Gast, bleibt sein Tisch, bis er geht.
## Das feste Bild gehört weiter `ShopFronts` (`hide_piece`, `hide_parasol`), der Körper beim Näherkommen `PhysProps`: Was drinnen ist, ist dort „weg“.
## Verrückte und umgeworfene Stücke bleiben, wo sie liegen. Sendet `tische_geraeumt {shop, out, pos}`.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")
const SIZES := {"chair": Vector3(0.47, 0.90, 0.50), "table": Vector3(0.72, 0.75, 0.72)}

var groups: Array[Dictionary] = []       # je Lokal: {shop, place, at, entries, parasols, on, job, …}
var stats := {"out": 0, "in": 0, "carried": 0, "folded": 0}
var _sys: HauslebenSystem
var _fronts: ShopFronts
var _props: PhysProps
var _turn := 0
var _platz: Node
var _moving := false


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	_fronts = get_tree().get_first_node_in_group(ShopFronts.GROUP) as ShopFronts


## Welche Tische und Schirme gehören zu welchem Lokal? Das nächste mit Bewirtung, vor dessen Front sie stehen.
func _sort() -> void:
	_props = _sys.game.get("physprops") as PhysProps
	var helfer := _sys.part("helfer")
	if _fronts == null or helfer == null or _props == null or _props.front_entries.is_empty():
		return
	var hosts: Array = helfer.places.values().filter(func(p: Dictionary) -> bool: return String(p["kind"]) in B.TABLE_KINDS)
	var by := {}
	for e: Dictionary in _props.front_entries:
		var g := _group(by, hosts, _table_at(e))
		if not g.is_empty():
			g["entries"].append(e)
	for p: Dictionary in _fronts.parasols:
		var g := _group(by, hosts, (p["xf"] as Transform3D).origin)
		if not g.is_empty():
			g["parasols"].append({"p": p, "node": null, "fold": 0.0})


func _table_at(e: Dictionary) -> Vector3:
	var t: Array = _fronts.tables[int(e["front"]["table"])]
	return Vector3(float(t[0]), ShopFronts.FLOOR, float(t[1]))


func _group(by: Dictionary, hosts: Array, at: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var least := 9.0
	for p: Dictionary in hosts:
		var q := (p["xf"] as Transform3D).affine_inverse() * at
		if q.z < -0.5:
			continue
		var d := Vector2(maxf(absf(q.x) - float(p["plan"]["w"]) * 0.5, 0.0) * 3.0, q.z).length()
		if d < least:
			least = d
			best = p
	if best.is_empty():
		return {}
	if not by.has(best["shop"]):
		var g := {"shop": best["shop"], "place": best, "at": at, "entries": [], "parasols": [], "on": true, "job": {}, "wait": 0.0}
		by[best["shop"]] = g
		groups.append(g)
	return by[best["shop"]]


func clear() -> void:
	for g in groups:
		_stop(g)
		_set_all(g, true)
		for u: Dictionary in g["parasols"]:
			if is_instance_valid(u["node"]):
				(u["node"] as Node).queue_free()
			if u.has("mine"):
				_fronts.hide_parasol(u["p"], false)
	groups.clear()


## Ohne Rechnen auf der niedrigsten Stufe: Der Stand bleibt, nur laufende Arbeit endet.
func rest() -> void:
	for g in groups:
		_stop(g)


func _open(g: Dictionary) -> bool:
	return _sys.open_at(g["place"]["def"], minf(B.TABLE_EARLY.x + B.TABLE_EARLY.y * (g["entries"] as Array).size(), B.TABLE_EARLY.z))


## Muss das Rollgitter dieses Ladens noch warten, weil Leute mit Tischen unterwegs sind?
func waiting(shop: String) -> bool:
	for g in groups:
		if g["shop"] == shop:
			return not bool(g["on"]) and (not (g["job"] as Dictionary).is_empty() or bool(g.get("more", false))) and _sys.clock() - float(g["wait"]) < B.TABLE_GATE_WAIT
	return false


func pace() -> int:
	return 1 if _moving else 8


func tick(delta: float) -> void:
	if groups.is_empty():
		_sort()
		if groups.is_empty():
			return
	if _sys.jumped:
		for g in groups:
			g["on"] = _open(g)
			_stop(g)
			_set_all(g, g["on"])
			for u: Dictionary in g["parasols"]:
				_parasol(u, g["on"], 1.0e3)
		return
	_moving = false
	for i in 3:                                      # reihum
		_turn = (_turn + 1) % groups.size()
		_check(groups[_turn])
	for g in groups:
		if not (g["job"] as Dictionary).is_empty():
			_moving = true
			_follow(g, delta)
		if bool(g.get("folding", false)):
			g["folding"] = false
			for u: Dictionary in g["parasols"]:
				if _parasol(u, g["on"], delta):
					g["folding"] = true
					_moving = true


func _far(g: Dictionary) -> float:
	return (g["at"] as Vector3).distance_to(_sys.player_pos())


func _seen(g: Dictionary) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and (g["entries"] as Array).any(func(e: Dictionary) -> bool: return cam.is_position_in_frustum((e["front"]["xf"] as Transform3D).origin + Vector3(0, 0.5, 0)))


func _check(g: Dictionary) -> void:
	var on := _open(g)
	if on != g["on"]:
		g["on"] = on
		g["wait"] = _sys.clock()
		_stop(g)
	g["folding"] = not (g["parasols"] as Array).is_empty()
	if not (g["job"] as Dictionary).is_empty():
		return
	var left := _left(g)
	g["more"] = not left.is_empty() and _far(g) < B.GOODS_SEEN
	if left.is_empty():
		return
	if _far(g) > B.GOODS_SEEN or not _sys.open_at(g["place"]["def"], -0.3) and not bool(g["on"]) and not _seen(g):       # zu spät für jemanden zum Tragen: verschwindet, wenn keiner hinsieht
		_set_all(g, on)
		if _left(g).is_empty():
			_done(g)
		return
	var helfer := _sys.part("helfer")
	var movable := left.filter(func(e: Dictionary) -> bool: return _fronts.piece_ready(e["front"]))
	if movable.is_empty() or helfer == null or helfer.crew.size() >= B.HELP_MAX or not (helfer._of(g["shop"]) as Dictionary).is_empty():
		return
	_begin(g, movable, helfer)


## Was noch umzuräumen ist und sich gerade umräumen lässt.
func _left(g: Dictionary) -> Array:
	return (g["entries"] as Array).filter(func(e: Dictionary) -> bool:
		if g["on"]:
			return e.has("drin")
		if e.has("gone") or e["still"] != null or _fronts.piece_occupied(e["front"]) and not bool(e["front"]["hidden"]):
			return false
		return e["body"] == null or _at_home(e))


func _at_home(e: Dictionary) -> bool:
	var b: Variant = e["body"]
	if not is_instance_valid(b) or (b as Node).has_meta("carried"):
		return false
	var home: Transform3D = e["front"]["xf"]
	return (b as Node3D).global_position.distance_to(home.origin) < 0.04 and (b as Node3D).global_basis.y.y > 0.995


func _hide(e: Dictionary, away: bool) -> void:
	if away == e.has("drin"):
		return
	if away:
		if e["body"] != null:
			_props._front_home(e)
		e["gone"] = true
		e["drin"] = true
	else:
		e.erase("gone")
		e.erase("drin")
	_fronts.hide_piece(e["front"], away)


func _set_all(g: Dictionary, on: bool) -> void:
	for e: Dictionary in g["entries"]:
		if on:
			_hide(e, false)
		elif e in _left({"on": false, "entries": [e]}):
			_hide(e, true)


func _done(g: Dictionary) -> void:
	stats["out" if g["on"] else "in"] += 1
	Events.send("tische_geraeumt", {"shop": g["shop"], "out": g["on"], "pos": g["at"]})


# --- Tragen ----------------------------------------------------------------------------------------------------------------------------------------

## Eine Runde: ein paar Stücke, dann schaut `_check` neu. Hinein zuerst, was der Tür am nächsten steht, hinaus das Fernste; der Tisch geht nach seinen Stühlen.
func _begin(g: Dictionary, list: Array, helfer: Node) -> void:
	var door := RoomPlan.xf(g["place"]["plan"]) * RoomPlan.door(g["place"]["plan"], 1.0)
	var rank := func(e: Dictionary) -> float:
		return _table_at(e).distance_to(door) + (0.2 if e["kind"] == "table" else 0.0)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (rank.call(a) < rank.call(b)) != bool(g["on"]))
	var job := {"shop": g["shop"], "on": g["on"], "pieces": [], "hired": true, "wait": 0.0, "age": 0.0}
	for e: Dictionary in list.slice(0, B.TABLE_ROUND):
		var home: Transform3D = e["front"]["xf"]
		var node := _held(e)
		add_child(node)
		node.global_transform = home
		node.visible = false
		var side := -home.basis.z                    # hinter der Lehne; an den Tisch von der Tür her
		if e["kind"] == "table":
			side = (door - home.origin) * Vector3(1, 0, 1)
			side = side.normalized() if side.length() > 0.1 else home.basis.z
		job["pieces"].append({"node": node, "home": home, "size": SIZES[e["kind"]], "push": false, "there": not bool(g["on"]), "busy": false, "side": side, "entry": e})
	if not helfer.ask("goods", g["shop"], {"steps": _sys.part("auslagen")._steps.bind(job)}):
		for p: Dictionary in job["pieces"]:
			(p["node"] as Node).queue_free()
		return
	g["job"] = job


## Zeigt, was gerade getragen wird, und hält das feste Bild am Stand der Arbeit.
func _follow(g: Dictionary, delta: float) -> void:
	var job: Dictionary = g["job"]
	job["age"] = float(job["age"]) + delta
	var open := false
	for p: Dictionary in job["pieces"]:
		var e: Dictionary = p["entry"]
		if bool(p["busy"]) and not bool(g["on"]) and not e.has("drin"):
			_hide(e, true)
			stats["carried"] += 1
		elif p["there"] and bool(g["on"]) and e.has("drin"):
			_hide(e, false)
			(p["node"] as Node3D).visible = false
			stats["carried"] += 1
		elif not p["there"] and not bool(g["on"]) and not e.has("drin"):
			_hide(e, true)
		if p["there"] and not bool(g["on"]) and not bool(p["busy"]) and e.has("drin"):       # wer trug, ist weggelaufen: Es steht wieder da
			_hide(e, false)
			(p["node"] as Node3D).visible = false
		if p["there"] != g["on"]:
			open = true
	if not open:
		_stop(g)
		if _left(g).is_empty():
			_done(g)
	elif not bool(job["hired"]) or float(job["age"]) > B.TABLE_ROUND_TIME or _far(g) > B.GOODS_SEEN + 20.0:
		_stop(g)


func _stop(g: Dictionary) -> void:
	var job: Dictionary = g["job"]
	g["job"] = {}
	for p: Dictionary in job.get("pieces", []):
		if is_instance_valid(p["node"]):
			(p["node"] as Node).queue_free()


## Dasselbe Aussehen wie draußen, am Vorzeige-Platz die neue Form.
func _held(e: Dictionary) -> Node3D:
	var pivot := Node3D.new()
	var mi := MeshInstance3D.new()
	pivot.add_child(mi)
	mi.mesh = _props._mesh_for(e["kind"], int(e["front"]["variant"]))
	if bool(e["front"].get("neu", false)) and not PlatzMoebel.meshes.is_empty():
		if not is_instance_valid(_platz):
			var list: Array = (_sys.game.systems.get("platz") as Node).find_children("*", "PlatzMoebel", true, false) if _sys.game.systems.get("platz") != null else []
			_platz = list[0] if not list.is_empty() else null
		if _platz != null:
			mi.mesh = PlatzMoebel.meshes[_platz.call("_look", e["front"])]
			mi.material_override = PlatzMoebel.material()
			mi.transform = _platz.call("_place_of", e["front"])
	return pivot


# --- Schirme ---------------------------------------------------------------------------------------------------------------------------------------

## Klappt den Schirm zu bzw. auf. Zugeklappt ist er ein eigener Körper (`Parasol`), den man umfahren kann wie den offenen. true, solange er sich bewegt.
func _parasol(u: Dictionary, on: bool, delta: float) -> bool:
	var p: Dictionary = u["p"]
	var b: Variant = u["node"]
	if b != null and not is_instance_valid(b):
		u["node"] = null
		b = null
	var near := (p["xf"] as Transform3D).origin.distance_to(_sys.eye()) < B.PARASOL_SEEN
	if b == null:
		if on:
			if u.has("mine"):
				u.erase("mine")
				_fronts.hide_parasol(p, false)
			return false
		if not bool(p["open"]) or not near or not _fronts.parasol_ready(p) or bool(p["hidden"]) and not u.has("mine"):
			return false
		var fresh := Parasol.new()
		fresh.setup(_fronts.parasol_meshes(p), true)
		add_child(fresh)
		fresh.global_transform = p["xf"]
		fresh.freeze = true
		fresh.set_meta("hausleben", true)
		_fronts.hide_parasol(p, true)
		u["mine"] = true
		u["node"] = fresh
		u["fold"] = 0.0 if delta < 1.0 and _far_eye(p) < 40.0 and not u.has("was") else 1.0
		u["was"] = true
		fresh.fold = u["fold"]
		fresh._pose()
		b = fresh
	var body := b as Parasol
	if body.stage > 0 or body.falling or body.global_position.distance_to((p["xf"] as Transform3D).origin) > 0.25:
		if not near:
			body.queue_free()
			u["node"] = null
		return false                                    # umgeworfen: bleibt liegen, bis man weit weg ist
	if not near:
		body.queue_free()
		u["node"] = null
		return false
	var want := 0.0 if on else 1.0
	if float(u["fold"]) == want:
		if on:
			body.queue_free()
			u["node"] = null
			u.erase("was")
			u.erase("mine")
			_fronts.hide_parasol(p, false)
		elif body.freeze:
			body.freeze = false
			body.sleeping = true
			body._outline()
		return false
	if absf(float(u["fold"]) - want) > 0.99 and delta < 1.0:
		HausTon.at(self, "markise_halt", body.global_position + Vector3(0, 2, 0), -10.0, 20.0)
		stats["folded"] += 1
	body.freeze = true
	u["fold"] = move_toward(float(u["fold"]), want, delta / B.PARASOL_FOLD)
	body.fold = u["fold"]
	body._pose()
	return true


func _far_eye(p: Dictionary) -> float:
	return (p["xf"] as Transform3D).origin.distance_to(_sys.eye())


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Hausleben", "Tische ringsum hinein- bzw. hinaustragen", func() -> String:
		var n := 0
		for g in groups:
			if _far(g) < 40.0:
				_stop(g)
				_set_all(g, not bool(g["on"]))
				n += 1
		return "Bei %d Lokalen wird gleich geräumt" % n if n > 0 else "Hier stehen keine Tische")
