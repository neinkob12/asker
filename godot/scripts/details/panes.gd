extends Node3D
## Schaufenster und Hausfenster gehen zu Bruch (Auftrag 67, docs/details.md, „Scheiben“). Wer Glas trifft, schickt
##   Events.send("glass_hit", {"pos": Ort, "dir": Richtung, "source": Zeile aus GlassBalance.SOURCES, "claimed": false})
## (Schüsse und Schläge `shot.gd`, Geworfenes `throwable.gd` und `throw_hit.gd`). Autos und Explosionen kommen über ihre eigenen Ereignisse.
## Dieses Skript sucht die Scheibe dazu, merkt sich Treffer, lässt sie herausfallen, meldet Alarm und Straftat und repariert am nächsten Tag.
## Gezeichnet wird alles in den Shadern, die das Glas ohnehin zeichnen (`shaders/bruch.gdshaderinc`): Es kommt keine Fläche dazu.

const B := preload("res://scripts/details/glass_balance.gd")

## Kennung → {id, c: Mitte (Welt), yaw, hw, hh, shop: Kennung des Ladens oder "", span: Nummer des Fensters, hits: [[x, y, Stärke] …],
##   seed, at: Spielstunde des Bruchs, board: hängen Platten?}
var _gates := {}                         # Ladenkennung → Eintrag von `ShopFront` (Rollgitter)
var panes := {}
var stats := {"cracks": 0, "falls": 0, "alarms": 0, "repairs": 0}
var _sys: DetailsSystem
var _bits := {}                          # Kennung → [GlassBits …]
var _boards := {}                        # Kennung → Node3D
var _spans := {}                         # "Laden#Fenster" → {body, owner, mine}: Scheibenkörper echter Läden
var _shops := {}                         # Laden → Uhrzeit (s) des letzten Alarms
var _bells: Array = []                   # laufende Alarme {node, light, left}
var _dirty := false
var _shown := -1
var _wait := 0.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0
var _glass_sounds: Array = []


func setup(sys: DetailsSystem) -> void:
	_sys = sys
	_rng.randomize()
	for path: String in ["res://assets/audio/wreck/glass_0.wav", "res://assets/audio/wreck/glass_1.wav"]:
		if ResourceLoader.exists(path):
			_glass_sounds.append(load(path))
	for i in 4:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
		p.max_distance = 150.0
		p.unit_size = 14.0
		add_child(p)
		_voices.append(p)
	Events.on("glass_hit", _on_glass_hit)
	Events.on("vehicle_crashed", _on_crashed)
	Events.on("vehicle_exploded", _on_blast)
	Events.on("vehicle_blast", _on_blast)


func _exit_tree() -> void:
	Events.off("glass_hit", _on_glass_hit)
	Events.off("vehicle_crashed", _on_crashed)
	Events.off("vehicle_exploded", _on_blast)
	Events.off("vehicle_blast", _on_blast)
	panes.clear()
	_push()                              # die Materialien leben länger als dieser Knoten


func tick(delta: float) -> void:
	_clock += delta
	for b: Dictionary in _bells:
		_ring(b, delta)
	_wait -= delta
	if _wait > 0.0 and not _dirty:
		return
	_wait = 0.5
	_bells = _bells.filter(func(b: Dictionary) -> bool: return float(b["left"]) > 0.0)
	if panes.is_empty() and _shown <= 0:
		return
	_look_after()
	_push()
	_dirty = false


# ------------------------------------------------------------------------------------------------------ Treffer

func _on_glass_hit(d: Dictionary) -> void:
	var src: Dictionary = B.SOURCES.get(String(d.get("source", "shot")), B.SOURCES["shot"])
	var pos: Vector3 = d["pos"]
	var dir: Vector3 = (d.get("dir", Vector3.ZERO) as Vector3)
	var pane := find(pos, dir)
	if pane.is_empty():
		return
	d["claimed"] = true
	hit_pane(pane, pos, dir, src, bool(d.get("player", _by_player(pos, dir))))


## Trifft eine Scheibe (aus `find` oder `near`) an der Stelle `pos`.
func hit_pane(pane: Dictionary, pos: Vector3, dir: Vector3, src: Dictionary, player: bool) -> void:
	var id := String(pane["id"])
	var old: bool = panes.has(id)
	if old:
		pane = panes[id]
	else:
		if panes.size() >= B.MAX:
			_drop_farthest()
		pane["hits"] = []
		pane["seed"] = _rng.randf()
		pane["at"] = GameState.abs_hour()
		pane["board"] = false
		panes[id] = pane
	if bool(pane["board"]):
		return
	var q := local(pane, pos, dir)
	q = q.clamp(Vector2(-pane["hw"], -pane["hh"]) * 0.96, Vector2(pane["hw"], pane["hh"]) * 0.96)
	var hits: Array = pane["hits"]
	for h: Array in hits:
		if int(h[2]) == 2 and (pane["shop"] != "" or Vector2(h[0], h[1]).distance_to(q) < 0.35):
			return                       # dort ist kein Glas mehr
	var fall := _rng.randf() < float(src["next"] if not hits.is_empty() else src["fall"])
	if fall:
		if pane["shop"] != "":
			hits.clear()
		elif hits.size() >= 3:
			hits.pop_front()
		hits.append([q.x, q.y, 2])
		_fall(pane, q, dir)
	elif hits.size() < 3:
		hits.append([q.x, q.y, 1])
		stats["cracks"] += 1
	else:
		return
	_dirty = true
	if not old or fall:
		_noise(pane, player, fall)


## Alle Scheiben um einen Punkt, die nächste zuerst.
func near(at: Vector3, radius: float, shops_only := false) -> Array:
	var out: Array = []
	for it: Dictionary in _fronts():
		var off := Vector2(at.x - float(it["x"]), at.z - float(it["z"]))
		if off.length() < radius + float(it["w"]) * 0.5 + 0.5 and not _shut(it):
			out.append_array(panes_of(it))
	if not shops_only:
		var all := ShotSurface.windows()
		var r := ceili(radius / ShotSurface.CELL)
		var c := Vector2i(floori(at.x / ShotSurface.CELL), floori(at.z / ShotSurface.CELL))
		var seen := {}
		for x in range(c.x - r, c.x + r + 1):
			for z in range(c.y - r, c.y + r + 1):
				for w: Array in all.get(Vector2i(x, z), []):
					var p := _house(w)
					if not seen.has(p["id"]):
						seen[p["id"]] = true
						out.append(p)
	out = out.filter(func(p: Dictionary) -> bool: return _gap(p, at) < radius)
	out.sort_custom(func(p: Dictionary, o: Dictionary) -> bool: return _gap(p, at) < _gap(o, at))
	return out


## Hinter dem Rollgitter (geschlossen oder leer stehend) ist die Scheibe geschützt.
func _shut(it: Dictionary) -> bool:
	if String(it["kind"]) == "leer":
		return true
	var shops: Node = (_sys.game.get("systems") as Dictionary).get("shops")
	var front: Object = shops.get("front") if shops != null else null
	if front == null:
		return false
	if _gates.is_empty():
		for e: Dictionary in front.get("_list"):
			_gates[e["key"]] = e
	var g: Variant = (_gates.get(it["key"], {}) as Dictionary).get("nodes", {}).get("gate")
	return g != null and is_instance_valid(g) and (g as Node3D).visible


## Die Scheibe, die ein Treffer bei `pos` aus Richtung `dir` meint, sonst leer.
func find(pos: Vector3, dir := Vector3.ZERO) -> Dictionary:
	for p: Dictionary in near(pos, 1.0):
		var q := local(p, pos, dir)
		if absf(q.x) < float(p["hw"]) + 0.03 and absf(q.y) < float(p["hh"]) + 0.03:
			return p
	return {}


## Punkt in der Ebene der Scheibe (x nach rechts von außen gesehen, y nach oben, Mitte 0/0), entlang der Schussrichtung.
func local(p: Dictionary, pos: Vector3, dir := Vector3.ZERO) -> Vector2:
	var out := _out(p)
	var d := pos - (p["c"] as Vector3)
	if dir.length() > 0.1:
		var f := dir.normalized()
		var along := f.dot(out)
		if absf(along) > 0.25:
			d -= f * (d.dot(out) / along)
	return Vector2(d.dot(_side(p)), d.y)


static func _out(p: Dictionary) -> Vector3:
	return Vector3(sin(float(p["yaw"])), 0, cos(float(p["yaw"])))


static func _side(p: Dictionary) -> Vector3:
	return Vector3(cos(float(p["yaw"])), 0, -sin(float(p["yaw"])))


static func _gap(p: Dictionary, at: Vector3) -> float:
	var d := at - (p["c"] as Vector3)
	var x := maxf(absf(d.dot(_side(p))) - float(p["hw"]), 0.0)
	var y := maxf(absf(d.y) - float(p["hh"]), 0.0)
	return Vector3(x, y, d.dot(_out(p))).length()


func _fronts() -> Array:
	var f := get_tree().get_first_node_in_group("shop_fronts")
	return f.get("items") if f != null else []


## Die Scheiben einer Ladenfront, aufgeteilt wie in tools/shop_fronts.py (`layout`, `window`).
static func panes_of(it: Dictionary) -> Array:
	var out: Array = []
	var w := float(it["w"])
	var pillar := 0.34 if w > 3.6 else 0.18
	var door := 1.9 if String(it["kind"]) in B.WIDE_DOOR and w > 6.0 else B.DOOR_W
	var dx := float(it["door_x"])
	if absf(dx + w * 0.5 - pillar) < 0.02:
		door = 0.0                       # zweite Seite eines Eckladens: nur Schaufenster
	var yaw := float(it.get("yaw", 0.0))
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var base := Vector3(float(it["x"]), 0, float(it["z"])) + Vector3(sin(yaw), 0, cos(yaw)) * B.FRONT_DEPTH
	var span := 0
	for gap: Vector2 in [Vector2(-w * 0.5 + pillar, dx - door * 0.5), Vector2(dx + door * 0.5, w * 0.5 - pillar)]:
		if gap.y - gap.x <= 0.7:
			continue
		var n := maxi(1, roundi((gap.y - gap.x) / 3.0))
		var step := (gap.y - gap.x - 0.22 * (n - 1)) / n
		for k in n:
			var x0 := gap.x + k * (step + 0.22)
			var cols := int(step / 1.7) + 1
			for c in cols:
				var a := x0 + step * c / cols + (0.06 if c == 0 else 0.025)
				var b := x0 + step * (c + 1) / cols - (0.06 if c == cols - 1 else 0.025)
				for y: Vector2 in [Vector2(B.PANE_LOW, B.PANE_MID - 0.022), Vector2(B.PANE_MID + 0.022, B.PANE_HIGH)]:
					out.append({"id": "%s/%d/%d/%d" % [it["key"], span, c, 0 if y.x < 1.0 else 1], "c": base + side * (a + b) * 0.5 + Vector3(0, (y.x + y.y) * 0.5, 0), "yaw": yaw,
						"hw": (b - a) * 0.5, "hh": (y.y - y.x) * 0.5, "shop": String(it["key"]), "span": span})
			span += 1
	return out


static func _house(w: Array) -> Dictionary:
	var at: Vector3 = w[0]
	var across: Vector3 = w[1]
	return {"id": "h%d/%d/%d" % [roundi(at.x * 10.0), roundi(at.y * 10.0), roundi(at.z * 10.0)], "c": at + Vector3(0, float(w[3]) * 0.5, 0), "yaw": atan2(-across.z, across.x),
		"hw": float(w[2]), "hh": float(w[3]) * 0.5, "shop": "", "span": 0}


# ------------------------------------------------------------------------------------------------------ Was dann passiert

func _fall(p: Dictionary, q: Vector2, dir: Vector3) -> void:
	stats["falls"] += 1
	var half := Vector2(p["hw"], p["hh"])
	var mid: Vector3 = p["c"]
	if p["shop"] == "":                  # Haus: nur der getroffene Flügel
		half = Vector2(half.x * 0.5, minf(half.y, 0.6))
		mid += _side(p) * (signf(q.x) * half.x) + Vector3(0, clampf(q.y, -float(p["hh"]) + half.y, float(p["hh"]) - half.y), 0)
	var out := _out(p)
	var floor_y := _floor(mid + out * 0.5)
	var push := out * (0.5 if dir.dot(out) < 0.0 else 1.6) + dir.normalized() * 0.4
	_scatter(p, mid, half, floor_y, push, true)
	_say(mid, 2.0)
	if p["shop"] != "":
		_refresh_span(String(p["shop"]), int(p["span"]))


func _scatter(p: Dictionary, mid: Vector3, half: Vector2, floor_y: float, push: Vector3, flying: bool) -> void:
	var bits := GlassBits.new()
	add_child(bits)
	bits.setup(mid, float(p["yaw"]), half, floor_y, push, int(float(p["seed"]) * 100000.0), flying and DetailsSystem.level() < 3)
	if not _bits.has(p["id"]):
		_bits[p["id"]] = []
	(_bits[p["id"]] as Array).append(bits)


func _floor(at: Vector3) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3(0, -30, 0), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else 0.14


func _say(at: Vector3, db: float) -> void:
	if _glass_sounds.is_empty() or not Sfx.enabled:
		return
	var v := _voices[_voice]
	_voice = (_voice + 1) % _voices.size()
	v.stream = _glass_sounds[_rng.randi() % _glass_sounds.size()]
	v.global_position = at
	v.volume_db = db
	v.pitch_scale = _rng.randf_range(0.78, 0.98)
	v.play()


## Alarm, Straftat und erschrockene Leute.
func _noise(p: Dictionary, player: bool, fell: bool) -> void:
	var at: Vector3 = p["c"]
	if not fell:
		_say(at, -7.0)
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped != null and not ped.dead and ped.global_position.distance_to(at) < B.SCARE:
			ped.panic(at)
	if player:
		Events.send("crime", {"kind": B.CRIME, "pos": _sys.player_pos(), "severity": 30})
	var shop := String(p["shop"])
	if shop == "" or _clock - float(_shops.get(shop, -1000.0)) < B.ALARM_GAP:
		return
	_shops[shop] = _clock
	stats["alarms"] += 1
	Events.send("alarm", {"pos": at + _out(p) * 1.2, "shop": shop, "silent": false, "glass": true})
	_bells.append(_bell(at + Vector3(0, 2.0, 0) + _out(p) * 0.16))


## Sirene und Blitzlicht über dem Schaufenster.
func _bell(at: Vector3) -> Dictionary:
	var box := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.07
	m.bottom_radius = 0.09
	m.height = 0.14
	m.radial_segments = 10
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.32, 0.05)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.35, 0.05)
	mat.emission_energy_multiplier = 0.2
	m.material = mat
	box.mesh = m
	add_child(box)
	box.global_position = at
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.12)
	light.omni_range = 9.0
	light.light_energy = 0.0
	box.add_child(light)
	light.position = Vector3(0, 0.1, 0)
	var s := AudioStreamPlayer3D.new()
	s.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	s.stream = load("res://assets/audio/crime/alarm.wav") if ResourceLoader.exists("res://assets/audio/crime/alarm.wav") else null
	s.unit_size = 22.0
	s.max_distance = 180.0
	box.add_child(s)
	return {"node": box, "light": light, "sound": s, "mat": mat, "left": B.ALARM_SECONDS}


func _ring(b: Dictionary, delta: float) -> void:
	b["left"] = float(b["left"]) - delta
	if float(b["left"]) <= 0.0:
		if is_instance_valid(b["node"]):
			(b["node"] as Node).queue_free()
		return
	var on := fposmod(float(b["left"]) * 1.6, 1.0) > 0.72
	(b["light"] as OmniLight3D).light_energy = lerpf(0.5, 1.8, _sys.game.get("day_night").night) if on else 0.0
	(b["mat"] as StandardMaterial3D).emission_energy_multiplier = 7.0 if on else 0.2
	var s := b["sound"] as AudioStreamPlayer3D
	if s.stream != null and not s.playing and Sfx.enabled:
		s.play()


func _by_player(pos: Vector3, dir: Vector3) -> bool:
	var from := _sys.player_pos() + Vector3(0, 1.5, 0)
	var to := pos - from
	return to.length() < 2.5 or (to.length() < 140.0 and dir.length() > 0.1 and to.normalized().dot(dir.normalized()) > 0.985)


func _on_crashed(d: Dictionary) -> void:
	if float(d.get("severity", 0.0)) < B.CAR_SEVERITY:
		return
	var v := d.get("vehicle") as Node3D
	if v == null:
		return
	var at: Vector3 = d["pos"]
	at.y = maxf(at.y, 1.1)
	var vel: Vector3 = v.get("linear_velocity") if v.get("linear_velocity") is Vector3 else -v.global_basis.z
	var mine := bool(v.get("driven")) if v.get("driven") != null else false
	for p: Dictionary in near(at, B.CAR_REACH):
		hit_pane(p, p["c"], vel, B.SOURCES["car"], mine)


func _on_blast(d: Dictionary) -> void:
	var at: Vector3 = d["pos"]
	var r := B.BLAST_RADIUS * sqrt(clampf(float(d.get("blast", 1.0)), 0.2, 2.5))
	var n := 0
	var fronts := 0
	for p: Dictionary in near(at, r):
		var c: Vector3 = p["c"]
		var away := c - at
		if away.dot(_out(p)) > -0.4:     # die Scheibe schaut weg
			continue
		if n >= B.BLAST_MAX:
			break
		if p["shop"] != "":              # nicht nur Schaufenster: der Rest bleibt für die Wohnungen darüber
			fronts += 1
			if fronts > B.BLAST_FRONTS:
				continue
		n += 1
		var far := away.length() / r
		var spot := c + _side(p) * _rng.randf_range(-0.7, 0.7) * float(p["hw"]) + Vector3(0, _rng.randf_range(-0.6, 0.6) * float(p["hh"]), 0)
		hit_pane(p, spot, away, B.SOURCES["blast"] if far < 0.55 or _rng.randf() > far else B.SOURCES["stab"], false)


# ------------------------------------------------------------------------------------------------------ Echte Läden: durch das Loch geht es hindurch

## Der Körper einer echten Ladenscheibe reicht über das ganze Fenster. Fehlt ein Feld, ersetzen ihn Körper für die übrigen Felder.
func _refresh_span(shop: String, span: int) -> void:
	var key := "%s#%d" % [shop, span]
	var gone := {}
	for id: String in panes:
		var p: Dictionary = panes[id]
		if p["shop"] == shop and int(p["span"]) == span and _open(p):
			gone[id] = true
	var rec: Dictionary = _spans.get(key, {})
	if not rec.is_empty():
		var body := instance_from_id(int(rec["body"])) as StaticBody3D
		if is_instance_valid(rec["mine"]):
			(rec["mine"] as Node).queue_free()
		if body != null and (body.get_shape_owners() as PackedInt32Array).has(int(rec["owner"])):
			body.shape_owner_set_disabled(int(rec["owner"]), false)
		_spans.erase(key)
	if gone.is_empty():
		return
	var item := {}
	for it: Dictionary in _fronts():
		if String(it["key"]) == shop:
			item = it
	if item.is_empty():
		return
	var cells := panes_of(item).filter(func(p: Dictionary) -> bool: return int(p["span"]) == span)
	var first: Dictionary = panes[gone.keys()[0]]
	var out := _out(first)
	var c: Vector3 = first["c"]
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(c + out * 0.4, c - out * 0.5, 1))
	if hit.is_empty() or not hit["collider"] is StaticBody3D:
		return
	var wall := hit["collider"] as StaticBody3D
	var owner_id := wall.shape_find_owner(int(hit["shape"]))
	var box := wall.shape_owner_get_shape(owner_id, 0) as BoxShape3D if wall.shape_owner_get_shape_count(owner_id) == 1 else null
	if box == null or minf(box.size.x, box.size.z) > 0.05:
		return                           # kein echter Laden: dahinter ist die Hauswand
	wall.shape_owner_set_disabled(owner_id, true)
	var mine := StaticBody3D.new()
	mine.name = "Scheibenrest"
	mine.collision_layer = wall.collision_layer
	mine.collision_mask = 0
	add_child(mine)
	for p: Dictionary in cells:
		if gone.has(p["id"]):
			continue
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(float(p["hw"]) * 2.0 + 0.05, float(p["hh"]) * 2.0 + 0.05, 0.02)
		cs.shape = b
		mine.add_child(cs)
		var at: Vector3 = p["c"]
		cs.global_transform = Transform3D(Basis(Vector3.UP, float(p["yaw"])), at - out * (at - (hit["position"] as Vector3)).dot(out))
	_spans[key] = {"body": wall.get_instance_id(), "owner": owner_id, "mine": mine}


static func _open(p: Dictionary) -> bool:
	for h: Array in p["hits"]:
		if int(h[2]) == 2:
			return true
	return false


# ------------------------------------------------------------------------------------------------------ Danach: Platten, neue Scheibe

func _look_after() -> void:
	var now := GameState.abs_hour()
	var me := _sys.player_pos()
	for id: String in panes.keys():
		var p: Dictionary = panes[id]
		var far := (p["c"] as Vector3).distance_to(me)
		var next_morning := (floorf(float(p["at"]) / 24.0) + 1.0) * 24.0 + B.REPAIR_HOUR
		if now >= next_morning and (far > B.UNSEEN or now > next_morning + 24.0):
			repair(id)
			continue
		if not bool(p["board"]) and _open(p) and now > float(p["at"]) + B.BOARD_AFTER and far > B.UNSEEN:
			p["board"] = true
			_sweep(id)
			_board(p)
		if p["shop"] != "" and far < 40.0 and _open(p) and not bool(p["board"]):
			var key := "%s#%d" % [p["shop"], int(p["span"])]
			if not _spans.has(key) or instance_from_id(int(_spans[key]["body"])) == null:
				_refresh_span(p["shop"], int(p["span"]))         # der Raum ist inzwischen neu entstanden


func repair(id: String) -> void:
	if not panes.has(id):
		return
	var p: Dictionary = panes[id]
	panes.erase(id)
	_sweep(id)
	if _boards.has(id):
		(_boards[id] as Node).queue_free()
		_boards.erase(id)
	if p["shop"] != "":
		_refresh_span(p["shop"], int(p["span"]))
	stats["repairs"] += 1
	_dirty = true


func _sweep(id: String) -> void:
	for b: Node in _bits.get(id, []):
		if is_instance_valid(b):
			b.queue_free()
	_bits.erase(id)


## Ist die Liste voll, wird die Scheibe repariert, die am weitesten weg ist.
func _drop_farthest() -> void:
	var worst := ""
	var d := -1.0
	for id: String in panes:
		var g := (panes[id]["c"] as Vector3).distance_to(_sys.player_pos())
		if g > d:
			d = g
			worst = id
	repair(worst)


## Sperrholz vor dem Loch, bis der Glaser kommt.
func _board(p: Dictionary) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_transform = Transform3D(Basis(Vector3.UP, float(p["yaw"])), (p["c"] as Vector3) + _out(p) * (0.05 if p["shop"] != "" else 0.10))
	var w := float(p["hw"]) * 2.0 + 0.10
	var h := float(p["hh"]) * 2.0 + 0.08
	var sheets := maxi(1, roundi(w / 1.1))
	for i in sheets:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(w / sheets - 0.012, h * (1.0 - 0.03 * (i % 2)), 0.018)
		b.material = _wood()
		mi.mesh = b
		root.add_child(mi)
		mi.position = Vector3(-w * 0.5 + w * (i + 0.5) / sheets, 0, 0.004 * (i % 2))
		mi.rotation.z = (fposmod(float(p["seed"]) * 13.0 + i * 0.37, 1.0) - 0.5) * 0.025
		mi.visibility_range_end = 90.0
	_boards[p["id"]] = root


static var _plank: Material


static func _wood() -> Material:
	if _plank == null:
		var m := StandardMaterial3D.new()
		m.resource_name = "wood"
		m.albedo_color = Color(0.60, 0.45, 0.28)
		_plank = Mats.prop_from(m)
	return _plank


# ------------------------------------------------------------------------------------------------------ Shader

func _materials() -> Array:
	return [Mats.shop_front_mesh(), RoomKit.glass_material(), Fassaden.material("fassade")]


func _push() -> void:
	var list := PackedVector4Array()
	var at := _sys.player_pos()
	for p: Dictionary in panes.values():
		var c: Vector3 = p["c"]
		if c.distance_to(at) > B.SHOW or bool(p["board"]):
			continue
		var h: Array = p["hits"]
		var a: Array = h[0] if h.size() > 0 else [0, 0, 0]
		var b: Array = h[1] if h.size() > 1 else [0, 0, 0]
		var e: Array = h[2] if h.size() > 2 else [0, 0, 0]
		list.append(Vector4(c.x, c.y, c.z, p["yaw"]))
		list.append(Vector4(p["hw"], p["hh"], p["seed"], a[2]))
		list.append(Vector4(a[0], a[1], b[0], b[1]))
		list.append(Vector4(e[0], e[1], b[2], e[2]))
	var n := list.size() >> 2
	if not _dirty and n == _shown:
		return
	_shown = n
	list.resize(128)
	for m: ShaderMaterial in _materials():
		m.set_shader_parameter("bruch", list)
		m.set_shader_parameter("bruch_zahl", n)


# ------------------------------------------------------------------------------------------------------ Spielstand, Testmenü

func clear() -> void:
	for id: String in panes.keys():
		repair(id)
	for b: Dictionary in _bells:
		if is_instance_valid(b["node"]):
			(b["node"] as Node).queue_free()
	_bells.clear()
	_shops.clear()


func save() -> Dictionary:
	var out: Array = []
	for p: Dictionary in panes.values():
		var c: Vector3 = p["c"]
		out.append([p["id"], c.x, c.y, c.z, p["yaw"], p["hw"], p["hh"], p["shop"], p["span"], p["hits"], p["seed"], p["at"], p["board"]])
	return {"panes": out}


func load_state(d: Dictionary) -> void:
	clear()
	for a: Array in d.get("panes", []):
		var p := {"id": String(a[0]), "c": Vector3(a[1], a[2], a[3]), "yaw": float(a[4]), "hw": float(a[5]), "hh": float(a[6]), "shop": String(a[7]), "span": int(a[8]),
			"hits": a[9], "seed": float(a[10]), "at": float(a[11]), "board": bool(a[12])}
		panes[p["id"]] = p
		if bool(p["board"]):
			_board(p)
		elif _open(p):
			var mid: Vector3 = p["c"]
			_scatter(p, mid, Vector2(p["hw"], p["hh"]), _floor(mid + _out(p) * 0.5), Vector3.ZERO, false)
	_dirty = true


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Details", "Scheiben zerschlagen", func() -> String:
		var n := 0
		for p: Dictionary in near(_sys.player_pos(), 22.0).slice(0, 8):
			hit_pane(p, p["c"], -_out(p), B.SOURCES["blast" if n % 2 == 0 else "stab"], false)
			n += 1
		return "%d Scheiben sind hin" % n if n > 0 else "Hier ist kein Fenster in der Nähe")
	add.call("Details", "Scheiben reparieren", func() -> String:
		clear()
		return "Alles wieder ganz")
