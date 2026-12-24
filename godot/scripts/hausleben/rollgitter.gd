extends Node3D
## Rollgitter (Auftrag 69, docs/hausleben.md): Die 442 Gitter der Läden verschwinden nicht mehr, sie laufen in ihren Kasten. Morgens gehen sie kurz vor
## der Öffnung hoch, abends steht erst eine Weile das halbe Gitter („wir schließen gleich“), dann fährt es ganz herunter.
## Netz und Stelle gehören weiter der Ladenfront (`ShopFront`); dieser Teil ist ihr `mover` und sagt nur, ob ein Gitter gebraucht wird und wie hoch es steht.
## Hört auf `gitter_hit {pos, power}` (etwas prallt dagegen), sendet `gitter_moved {key, shop, pos, open}`.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")

var moving: Array[Dictionary] = []
var states := {}                         # Laden-Kennung -> Stand
var stats := {"moves": 0, "blocked": 0}
var _sys: HauslebenSystem
var _front: ShopFront
var _mat: ShaderMaterial
var _gust := 5.0


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	if sys.shops != null:
		_front = sys.shops.get("front") as ShopFront
	_mat = _material()
	if _front == null or _front.fronts == null or _mat == null:
		return
	_front.mover = self
	Events.on("gitter_hit", _on_hit)
	Events.on("anprall", _on_crash)
	Events.on("weapon_fired", _on_shot)
	Events.on("vehicle_blast", _on_blast)


func _exit_tree() -> void:
	if is_instance_valid(_front) and _front.mover == self:
		_front.mover = null
	Events.off("gitter_hit", _on_hit)
	Events.off("anprall", _on_crash)
	Events.off("weapon_fired", _on_shot)
	Events.off("vehicle_blast", _on_blast)
	if _mat != null:
		Mats._glows.erase(_mat)


## Der Shader der Ladenfronten mit drei Zeilen mehr: Lamellen laufen nach oben in den Kasten (`hub`) und beben (`beben`).
static func _material() -> ShaderMaterial:
	var code: String = Mats.shop_front_mesh().shader.code
	var mark := "	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n"
	if not code.contains(mark) or not code.contains("void vertex() {"):
		push_warning("Rollgitter: shop_front.gdshader ist anders aufgebaut, die Gitter bewegen sich nicht")
		return null
	code = code.replace("void vertex() {", "instance uniform vec4 gitter = vec4(0.0);      // hub (m), beben (m), Anteil offen, Zufall\nvoid vertex() {")
	code = code.replace(mark, """	if (VERTEX.y < 2.688) {
		VERTEX.y = min(VERTEX.y + gitter.x, 2.76);
		VERTEX.z += gitter.y * sin(TIME * 71.0 + VERTEX.y * 9.0 + VERTEX.x * 3.0) * sin(clamp(VERTEX.y / 2.7, 0.0, 1.0) * 3.14);
	}
	VERTEX.y = mix(VERTEX.y, 2.835, smoothstep(0.97, 1.0, gitter.z));
""" + mark + "	v_world.y -= gitter.x;\n")
	code = code.replace("#include \"", "#include \"res://shaders/")      # ohne eigene Datei gelten keine Pfade daneben
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("night", Mats.shop_front_mesh().get_shader_parameter("night"))
	Mats._glows.append(m)
	return m


# --- Schnittstelle für ShopFront ------------------------------------------------------------------------------------------------------------

## Braucht dieser Laden gerade sein Gitter? `closed`: Laden ist zu.
func want(e: Dictionary, what: String, on: bool) -> bool:
	if what != "gate":
		var goods := _sys.part("auslagen")
		return goods.want(e, on) if goods != null else on
	var key: String = e["key"]
	var goal := _goal(e, on)
	if not states.has(key):
		var own := HauslebenSystem.luck(key, 11)
		states[key] = {"key": key, "e": e, "open": goal, "goal": goal, "speed": 0.0, "by_hand": own < B.GATE_HAND_SHARE, "own": own, "shake": 0.0, "wait": 0.0, "node": null, "sound": null}
	var s: Dictionary = states[key]
	if s["goal"] != goal:
		s["goal"] = goal
		if _sys.jumped or _far(e) > B.GATE_SEEN:
			s["open"] = goal
			_show(s)
		elif not moving.has(s):
			moving.append(s)
	return float(s["open"]) < 1.0 or goal < 1.0


## Das Netz ist gerade entstanden.
func born(e: Dictionary, what: String, node: MeshInstance3D) -> void:
	if what != "gate" or not states.has(e["key"]):
		return
	node.material_override = _mat
	states[e["key"]]["node"] = node
	_show(states[e["key"]])


## Wie weit offen soll es stehen? 1 ganz, 0 zu, dazwischen kurz vor Ladenschluss und beim Aufschließen.
func _goal(e: Dictionary, closed: bool) -> float:
	var own := HauslebenSystem.luck(e["key"], 12)
	if closed:
		var tables := _sys.part("tische")
		if tables != null and tables.waiting(e["shop"]):
			return 1.0                                       # erst kommen die Tische herein
		if _sys.open_at(e["kind_def"], B.GATE_EARLY * (0.4 + own)):
			return 1.0 if own > 0.45 else B.GATE_HALF      # jemand ist schon da und macht alles fertig
		return 0.0
	if own < B.GATE_HALF_SHARE and not _sys.open_at(e["kind_def"], B.GATE_LAST):
		return B.GATE_HALF
	return 1.0


func _far(e: Dictionary) -> float:
	return (e["pos"] as Vector3).distance_to(_sys.player_pos())


# --- Ablauf ----------------------------------------------------------------------------------------------------------------------------------

func pace() -> int:
	return 1 if not moving.is_empty() else 8


func tick(delta: float) -> void:
	if _front == null:
		return
	if _sys.jumped:
		_front.update_all()
		for s: Dictionary in states.values():
			if s["open"] != s["goal"]:
				s["open"] = s["goal"]
				_show(s)
		for s in moving:
			_silence(s)
		moving.clear()
	for i in range(moving.size() - 1, -1, -1):
		if not _move(moving[i], delta):
			_silence(moving[i])
			moving.remove_at(i)
	if _sys.wind > 0.4:
		_gust -= delta
		if _gust < 0.0:
			_gust = randf_range(2.5, 9.0) / _sys.wind
			_rattle_by_wind()


func _move(s: Dictionary, delta: float) -> bool:
	s["shake"] = move_toward(lerpf(s["shake"], 0.0, minf(delta * 5.0, 1.0)), 0.0, delta * 0.0008)
	var d: float = s["goal"] - s["open"]
	if d != 0.0:
		if s["wait"] > 0.0:
			s["wait"] -= delta
		elif d < 0.0 and _someone_under(s):
			s["wait"] = B.GATE_WAIT                        # Lichtschranke: erst weiter, wenn die Tür frei ist
			s["shake"] = 0.006
			stats["blocked"] += 1
			HausTon.at(self, "gitter_halt", _at(s), -6.0)
		else:
			s["speed"] = _speed(s, signf(d))
			var was: float = s["open"]
			s["open"] = move_toward(was, s["goal"], float(s["speed"]) * delta)
			if s["by_hand"]:
				s["shake"] = maxf(s["shake"], 0.0045 * float(s["speed"]) / 0.4)
			else:
				s["shake"] = maxf(s["shake"], 0.0012)
			_sing(s)
			if s["open"] == s["goal"]:
				stats["moves"] += 1
				s["shake"] = 0.012 if s["goal"] == 0.0 else 0.006
				_silence(s)
				HausTon.at(self, "gitter_schlag" if s["goal"] == 0.0 else "gitter_halt", _at(s), 0.0 if s["by_hand"] else -5.0)
				Events.send("gitter_moved", {"key": s["key"], "shop": s["e"]["shop"], "pos": _at(s), "open": s["goal"]})
	if s["wait"] > 0.0:
		_silence(s)
	_show(s)
	return s["open"] != s["goal"] or float(s["shake"]) > 0.0001


## Anteil je Sekunde. Motor: gleichmäßig mit sanftem Anfang. Von Hand: hoch in drei Schüben, herunter mit Schwung.
func _speed(s: Dictionary, dir: float) -> float:
	if not s["by_hand"]:
		return 1.0 / B.GATE_MOTOR
	var p: float = s["open"]
	if dir < 0.0:
		return lerpf(0.75, 0.30, p)
	return 0.10 + 0.62 * maxf(sin(p * TAU * 1.5 + 0.7), 0.0)


## Das Netz des Gitters, null solange die Front nicht steht. Fronten verschwinden nach Abstand, auch mitten in der Fahrt.
func _net(s: Dictionary) -> MeshInstance3D:
	return s["node"] if is_instance_valid(s["node"]) else null


func _show(s: Dictionary) -> void:
	var n := _net(s)
	if n != null:
		n.set_instance_shader_parameter("gitter", Vector4(float(s["open"]) * 2.65, s["shake"], s["open"], s["own"]))


func _at(s: Dictionary) -> Vector3:
	return (s["e"]["pos"] as Vector3) + Vector3(0, 1.8, 0)


## Steht jemand in der Ladenzeile, wo das Gitter herunterkommt?
func _someone_under(s: Dictionary) -> bool:
	if float(s["open"]) < 0.25:
		return false
	var n := _net(s)
	if n == null:
		return false
	var inv := n.global_transform.affine_inverse()
	var box := n.get_aabb()
	for p: Node3D in [_sys.game.player] + get_tree().get_nodes_in_group("pedestrians"):
		var q := inv * p.global_position
		if absf(q.z - 0.24) < 0.42 and q.x > box.position.x and q.x < box.end.x and absf(q.y) < 1.0:
			return true
	return false


# --- Beben ------------------------------------------------------------------------------------------------------------------------------------

func shake(s: Dictionary, much: float, db := -4.0) -> void:
	if float(s["open"]) > 0.9 or not is_instance_valid(s["node"]):
		return
	s["shake"] = maxf(s["shake"], much)
	if not moving.has(s):
		moving.append(s)
	HausTon.at(self, "gitter_scheppern", _at(s), db)


func _near(pos: Vector3, reach: float) -> Dictionary:
	var best := {}
	var far := reach
	for s: Dictionary in states.values():
		var n := _net(s)
		if n == null or not n.visible:
			continue
		var q := n.global_transform.affine_inverse() * pos
		var box := n.get_aabb()
		var d := Vector2(maxf(absf(q.x - box.get_center().x) - box.size.x * 0.5, 0.0), absf(q.z - 0.24)).length()
		if d < far:
			far = d
			best = s
	return best


func _on_hit(d: Dictionary) -> void:
	var s := _near(d["pos"], 1.5)
	if not s.is_empty():
		shake(s, clampf(0.01 * float(d.get("power", 1.0)), 0.004, 0.03), 0.0)


## Ein Fahrzeug ist gegen etwas gefahren (System `anprall`): Steht dort ein Gitter, scheppert es.
func _on_crash(d: Dictionary) -> void:
	_on_hit({"pos": d["pos"], "power": float(d.get("speed", 4.0)) * 0.4})


func _on_shot(d: Dictionary) -> void:
	var dir: Vector3 = d.get("dir", Vector3.ZERO)
	for s: Dictionary in states.values():
		var n := _net(s)
		if n == null or not n.visible or float(s["open"]) > 0.9 or _far(s["e"]) > 60.0:
			continue
		var inv := n.global_transform.affine_inverse()
		var p := inv * (d["pos"] as Vector3)
		var v := inv.basis * dir
		if v.z > -0.05 or p.z < 0.25:
			continue
		var h := p + v * ((0.24 - p.z) / v.z)
		var box := n.get_aabb()
		if h.x > box.position.x and h.x < box.end.x and h.y > 0.15 + float(s["open"]) * 2.65 and h.y < 2.8 and h.distance_to(p) < 60.0:
			shake(s, 0.010)
			return


func _on_blast(d: Dictionary) -> void:
	var at: Vector3 = d.get("pos", Vector3.INF)
	for s: Dictionary in states.values():
		var far := (s["e"]["pos"] as Vector3).distance_to(at)
		if far < 45.0:
			shake(s, 0.03 * (1.0 - far / 45.0) + 0.004, -2.0)


## Böen rütteln an einem geschlossenen Gitter in der Nähe.
func _rattle_by_wind() -> void:
	var all := states.values().filter(func(s: Dictionary) -> bool: return float(s["open"]) < 0.5 and is_instance_valid(s["node"]) and _far(s["e"]) < 30.0)
	if not all.is_empty():
		shake(all[randi() % all.size()], 0.003 + 0.004 * _sys.wind, -14.0)


# --- Klang, Testmenü -------------------------------------------------------------------------------------------------------------------------------

func _sing(s: Dictionary) -> void:
	if s["sound"] == null and _far(s["e"]) < 45.0 and moving.filter(func(o: Dictionary) -> bool: return o["sound"] != null).size() < B.GATE_LOOPS:
		s["sound"] = HausTon.loop(self, "gitter_hand" if s["by_hand"] else "gitter_motor", _at(s), -4.0, 45.0)
	var p: AudioStreamPlayer3D = s["sound"]
	if p != null and s["by_hand"]:
		p.pitch_scale = clampf(0.75 + float(s["speed"]) * 0.7, 0.7, 1.4)
		p.volume_db = linear_to_db(clampf(float(s["speed"]) / 0.6, 0.12, 1.0)) - 2.0


func _silence(s: Dictionary) -> void:
	if s["sound"] != null:
		(s["sound"] as Node).queue_free()
		s["sound"] = null


func clear() -> void:
	for s in moving:
		_silence(s)
	moving.clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Hausleben", "Rollgitter in der Nähe hoch und runter", func() -> String:
		var n := 0
		for s: Dictionary in states.values():
			if _far(s["e"]) < 40.0 and is_instance_valid(s["node"]) and not moving.has(s) and float(s["goal"]) < 0.5:
				s["open"] = 1.0
				moving.append(s)
				n += 1
		return "%d Gitter fahren herunter" % n if n > 0 else "Hier ist gerade keins zu (abends oder sonntags versuchen)")
	add.call("Hausleben", "Kurz vor Ladenschluss (17:55 Uhr)", func() -> String:
		_sys.game.day_night.hour = 17.9
		return "Gleich gehen die ersten Gitter herunter")
