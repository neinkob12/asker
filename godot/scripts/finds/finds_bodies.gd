class_name FindsBodies
extends Node3D
## Bewegliches Kleinleben (Auftrag 56): Kommt der Spieler (zu Fuß oder im Fahrzeug) nah an einen Sack, Karton, eine Dose oder Flasche,
## wird aus der Stelle im Netz ein echter Körper (`PhysProps.PropBody`, Gruppe `physprops`: Schieben, Schläge und Schüsse des Bestands
## wirken von selbst). Höchstens `BODY_MAX` zugleich und nur im Budget von `PhysBudget`. Liegt er weit weg und ruhig, geht er an seiner
## neuen Stelle zurück ins Netz. Dosen und Flaschen tritt der Spieler im Laufen weg (kein Hindernis), Säcke platzen bei harten Stößen.
## Dazu ein paar Tüten im Wind und Papier hinter schnellen Autos.

const B := preload("res://scripts/finds/finds_balance.gd")
const M := preload("res://scripts/finds/finds_models.gd")
## Masse, Reibung, Sprungkraft, Form (Anteil an der Hülle), rund (Kapsel liegend/stehend)
const SPECS := {
	"sack": {"mass": 4.0, "friction": 0.8, "bounce": 0.02, "shrink": 0.82, "damp": 0.9},
	"carton": {"mass": 1.4, "friction": 0.6, "bounce": 0.1, "shrink": 0.94, "damp": 0.8},
	"light": {"mass": 0.4, "friction": 0.6, "bounce": 0.05, "shrink": 0.95, "damp": 1.2},
	"can": {"mass": 0.12, "friction": 0.4, "bounce": 0.35, "shrink": 0.95, "damp": 0.35},
	"bottle": {"mass": 0.45, "friction": 0.35, "bounce": 0.25, "shrink": 0.95, "damp": 0.3},
	# Auftrag 63: was ein Auto vor sich herschiebt (`FindsChunks.KNOCK`); Körper werden sie nur kurz vor dem Wagen (`ObstaclesSystem`)
	"container": {"mass": 120.0, "friction": 0.5, "bounce": 0.02, "shrink": 0.96, "damp": 0.5},
	"bin": {"mass": 24.0, "friction": 0.45, "bounce": 0.05, "shrink": 0.94, "damp": 0.35},
	"barrier": {"mass": 16.0, "friction": 0.6, "bounce": 0.1, "shrink": 0.96, "damp": 0.4},
	"sofa": {"mass": 45.0, "friction": 0.8, "bounce": 0.02, "shrink": 0.95, "damp": 0.8},
	"mattress": {"mass": 15.0, "friction": 0.8, "bounce": 0.02, "shrink": 0.9, "damp": 1.0},
	"shelf": {"mass": 25.0, "friction": 0.6, "bounce": 0.05, "shrink": 0.92, "damp": 0.5},
	"cart": {"mass": 18.0, "friction": 0.25, "bounce": 0.1, "shrink": 0.9, "damp": 0.3},
	"chairs": {"mass": 14.0, "friction": 0.6, "bounce": 0.05, "shrink": 0.92, "damp": 0.6},
	"board": {"mass": 9.0, "friction": 0.6, "bounce": 0.05, "shrink": 0.92, "damp": 0.6},
	"parasol": {"mass": 22.0, "friction": 0.6, "bounce": 0.02, "shrink": 0.9, "damp": 0.5},
}

## Auftrag 65: volle Tonnen verlieren beim Umfahren Säcke: Modell danach, was herausfällt, wo die Öffnung sitzt (Höhe)
const SPILL := {
	"bin_full0": ["bin_shut0", ["sack_black0", "sack_black1"], 1.05], "bin_full1": ["bin_shut1", ["sack_yellow0", "sack_yellow1"], 1.05],
	"bin_full2": ["bin_shut2", ["carton", "carton_flat"], 1.05],
	"container_full0": ["container_black", ["sack_black0", "sack_blue", "sack_black1"], 1.25],
	"container_full1": ["container_black", ["sack_yellow0", "sack_yellow1", "sack_yellow0"], 1.25],
}
const SPILL_IMPACT := 2.2                # m/s: ab diesem Stoß fällt etwas heraus …
const SPILL_TILT := 0.75                 # … oder sobald sie so weit kippt (Hochachse · oben)

var chunks: FindsChunks
var ground: FindsGround
var game: Node
var bodies: Array = []                   # {body, cell, id, key, kind, age, kick_cd, torn}
var audio: Node
var wind := 0.25
var wet := 0.0
var bags: Array = []                     # {node, vel, spin, rest}
var draft: CPUParticles3D
var kicked := 0
var torn := 0
var spilled := 0
var _shapes := {}
var _mats := {}
var _t := 0.0
var _blow := 0.0
var _rng := RandomNumberGenerator.new()


func setup(g: Node, c: FindsChunks, gr: FindsGround, a: Node) -> void:
	game = g
	chunks = c
	ground = gr
	audio = a
	_rng.seed = 56
	chunks.cell_freed.connect(_on_cell_freed)
	for i in B.BAGS:
		var mi := WindBag.new()
		add_child(mi)
		bags.append({"node": mi, "vel": Vector3.ZERO, "spin": Vector3.ZERO, "rest": 0.0, "placed": false, "turn": WindBag.Turn.new()})
	draft = CPUParticles3D.new()
	draft.amount = 14
	draft.lifetime = 1.6
	draft.emitting = false
	draft.local_coords = false
	draft.mesh = M.mesh_of("flyer0")
	draft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draft.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	draft.emission_box_extents = Vector3(0.9, 0.05, 0.6)
	draft.direction = Vector3(0, 1, 0)
	draft.spread = 40.0
	draft.initial_velocity_min = 0.8
	draft.initial_velocity_max = 2.2
	draft.gravity = Vector3(0, -2.2, 0)
	draft.angular_velocity_min = -360.0
	draft.angular_velocity_max = 360.0
	draft.particle_flag_rotate_y = true
	draft.scale_amount_min = 0.35
	draft.scale_amount_max = 0.8
	draft.damping_min = 0.4
	draft.damping_max = 1.0
	add_child(draft)


func reset() -> void:
	for e in bodies:
		if is_instance_valid(e["body"]):
			(e["body"] as Node).queue_free()
	bodies.clear()
	for b in bags:
		b["placed"] = false
		(b["node"] as Node3D).visible = false


func _physics_process(delta: float) -> void:
	if game == null or not game.game_ready or chunks.plan == null:
		return
	var at: Vector3 = game.player_pos()
	if at.length() > B.MAP_LIMIT:
		return
	var speed := Vector3.ZERO
	var foot: bool = game.current_vehicle == null and game.player.active
	if foot:
		speed = game.player.velocity
	elif game.current_vehicle != null and "linear_velocity" in game.current_vehicle:
		speed = game.current_vehicle.linear_velocity
	elif game.current_vehicle != null and "velocity" in game.current_vehicle:
		speed = game.current_vehicle.velocity
	speed.y = 0.0
	_t -= delta
	if _t <= 0.0:
		_t = 0.1
		_activate(at + speed * (0.45 if not foot else 0.15), B.BODY_RADIUS if foot else B.BODY_RADIUS_CAR)
		_retire(at)
		_draft(at, speed, foot)
	if foot and speed.length() > 0.8:
		_kick(at, speed)
	_watch(delta)
	_fly(at, delta)


func _activate(at: Vector3, radius: float) -> void:
	if bodies.size() >= B.BODY_MAX or PhysBudget.over_budget():
		return
	var best: Array = []
	var here := FindsGround.cell_of(at)
	for x in range(here.x - 1, here.x + 2):
		for z in range(here.y - 1, here.y + 2):
			var c := Vector2i(x, z)
			if not chunks.cells.has(c):
				continue
			for m in chunks.cells[c]["movable"]:
				if m["gone"] or m.get("loose", false):
					continue
				var d := PhysProps._flat_d2(at, (m["xf"] as Transform3D).origin)
				if d < radius * radius:
					best.append([d, c, m])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(3, best.size()):
		if bodies.size() < B.BODY_MAX:
			if _carried((best[i][2]["xf"] as Transform3D).origin):
				spawn(best[i][1], best[i][2])
			else:
				best[i][2]["loose"] = true      # bleibt Bild


## Trägt der Boden der Physik hier? Auf der Wiese liegt er 16 cm unter dem sichtbaren Gras (`WorldBounds.DECAL_BANDS` nimmt sie aus der
## Kollision); ein Körper fiele hindurch.
func _carried(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.4, 0), p + Vector3(0, -0.06, 0), 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _shape(key: String, kind: String) -> Array:
	if not _shapes.has(key):
		var box: AABB = M.parts[key]["aabb"]
		var size := box.size * float(SPECS[kind]["shrink"])
		var sh: Shape3D
		var turn := Basis.IDENTITY
		if kind in ["can", "bottle"]:
			var cyl := CylinderShape3D.new()              # stehend entlang y, liegend entlang der längeren Seite
			var up := size.y > size.x and size.y > size.z
			cyl.height = size.y if up else maxf(size.x, size.z)
			cyl.radius = maxf(0.02, (minf(size.x, size.z) if up else size.y) * 0.5)
			if not up:
				turn = Basis(Vector3.BACK, PI * 0.5) if size.x > size.z else Basis(Vector3.RIGHT, PI * 0.5)
			sh = cyl
		else:
			var b := BoxShape3D.new()
			b.size = size
			sh = b
		_shapes[key] = [sh, Transform3D(turn, box.position + Vector3(box.size.x * 0.5, size.y * 0.5 - box.position.y, box.size.z * 0.5))]
	return _shapes[key]


## Aus der Instanz im Netz wird ein schlafender Körper an genau derselben Stelle.
func spawn(c: Vector2i, m: Dictionary) -> PhysProps.PropBody:
	var key: String = m["key"]
	var kind: String = FindsChunks.REACTIVE.get(key, FindsChunks.KNOCK.get(key, "light"))
	var spec: Dictionary = SPECS[kind]
	var info := _shape(key, kind)
	var b := PhysProps.PropBody.new()
	b.name = "Fund_%s" % key
	b.kind = "bottle" if kind == "bottle" else kind
	b.last_sound_ms = Time.get_ticks_msec() + 600
	b.mass = spec["mass"]
	b.collision_layer = PhysProps.LAYER
	b.collision_mask = PhysProps.MASK
	b.can_sleep = true
	b.contact_monitor = true
	b.max_contacts_reported = 2
	b.linear_damp = spec["damp"]
	b.angular_damp = spec["damp"] * 1.4
	b.continuous_cd = kind in ["can", "bottle"]
	b.com = (info[1] as Transform3D).origin
	b.height = (M.parts[key]["aabb"] as AABB).size.y
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = b.com
	if not _mats.has(kind):
		var pm := PhysicsMaterial.new()
		pm.friction = spec["friction"]
		pm.bounce = spec["bounce"]
		_mats[kind] = pm
	b.physics_material_override = _mats[kind]
	var cs := CollisionShape3D.new()
	cs.shape = info[0]
	cs.transform = info[1]
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.name = "Bild"
	mi.mesh = M.mesh_of(key)
	var xf: Transform3D = m["xf"]
	var sc := xf.basis.get_scale()
	mi.scale = sc
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind in ["sack", "carton"] or FindsChunks.KNOCK.has(key) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(mi)
	b.add_to_group("physprops")
	add_child(b)
	b.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0, 0.003, 0))
	if kind in ["can", "bottle", "light"] and game.player is PhysicsBody3D:
		b.add_collision_exception_with(game.player)      # der Fuß tritt sie weg (`_kick`), niemand stolpert über eine Dose
	b.sleeping = true
	if m["id"] != "":                               # was aus einer Tonne fällt, steht in keinem Netz
		chunks.hide_item(c, m)
	bodies.append({"body": b, "cell": c, "id": m["id"], "key": key, "kind": kind, "scale": sc, "cd": 0.0, "torn": false})
	return b


func _retire(at: Vector3) -> void:
	for i in range(bodies.size() - 1, -1, -1):
		var e: Dictionary = bodies[i]
		var b: PhysProps.PropBody = e["body"]
		if b.has_meta("carried"):
			continue  # in der Hand des Spielers
		var d2 := PhysProps._flat_d2(at, b.global_position)
		var lost := b.global_position.y < -2.0
		var full := bodies.size() >= B.BODY_MAX and d2 > 36.0 and b.sleeping
		if not lost and not full and (d2 < B.BODY_FREE * B.BODY_FREE or (not b.sleeping and d2 < 3600.0)):
			continue
		_store(e, not lost)
		bodies.remove_at(i)


func _store(e: Dictionary, keep: bool) -> void:
	var b: PhysProps.PropBody = e["body"]
	if keep and not e["torn"] and not e.get("extra", false) and not e.get("spilled", false):
		var xf := b.global_transform
		xf.basis = xf.basis.scaled_local(e["scale"])
		chunks.move_item(e["cell"], e["id"], xf)
	b.queue_free()


## Geht die Heimat-Zelle, gehen ihre Körper mit (der Tag merkt sich, wo sie lagen).
func _on_cell_freed(c: Vector2i) -> void:
	for i in range(bodies.size() - 1, -1, -1):
		if bodies[i]["cell"] == c:
			if is_instance_valid(bodies[i]["body"]):
				_store(bodies[i], true)
			bodies.remove_at(i)


## Der Fuß trifft Dosen, Becher und Flaschen.
func _kick(at: Vector3, speed: Vector3) -> void:
	for e in bodies:
		if e["cd"] > 0.0 or not (e["kind"] in ["can", "bottle", "light"]):
			continue
		var b: PhysProps.PropBody = e["body"]
		if PhysProps._flat_d2(at, b.global_position) > B.KICK_RANGE * B.KICK_RANGE or absf(b.global_position.y - at.y) > 0.6:
			continue
		var to := b.global_position - at
		to.y = 0.0
		if to.dot(speed) < -0.02:
			continue
		var dir := (speed.normalized() + to.normalized() * 0.5 + Vector3(_rng.randf_range(-0.25, 0.25), 0, _rng.randf_range(-0.25, 0.25))).normalized()
		var v := minf(speed.length() * B.KICK_SPEED, 8.0) * (1.0 if e["kind"] == "can" else 0.55)
		b.sleeping = false
		b.rest_time = 0.0
		b.linear_velocity = dir * v + Vector3(0, v * 0.22, 0)
		b.angular_velocity = Vector3(dir.z, _rng.randf_range(-0.6, 0.6), -dir.x) * v * 5.0
		e["cd"] = 0.45
		kicked += 1
		audio.play_at("can" if e["kind"] == "can" else ("glass" if e["kind"] == "bottle" else "bag"), b.global_position, -4.0 + v * 0.5)


func _watch(delta: float) -> void:
	for e in bodies:
		e["cd"] = maxf(0.0, float(e["cd"]) - delta)
		var b: PhysProps.PropBody = e["body"]
		if b.sleeping:
			continue
		if SPILL.has(e["key"]) and not e.get("spilled", false) and (b.last_impact > SPILL_IMPACT or b.global_transform.basis.y.y < SPILL_TILT):
			spill.call_deferred(e)
			e["spilled"] = true
		if e["kind"] == "sack" and not e["torn"] and b.last_impact > B.TEAR_IMPACT:
			tear(e)
		b.last_impact = 0.0


## Die Tonne kippt oder bekommt einen Schlag: Deckel zu, die Säcke fliegen in Fahrtrichtung heraus und bleiben als Körper liegen.
func spill(e: Dictionary) -> void:
	if not is_instance_valid(e["body"]):
		return
	var b: PhysProps.PropBody = e["body"]
	var how: Array = SPILL[e["key"]]
	((b.get_node("Bild")) as MeshInstance3D).mesh = M.mesh_of(how[0])
	audio.play_at("bag", b.global_position, 0.0)
	var up := b.global_transform.basis.y
	var push := b.linear_velocity.limit_length(9.0)
	# Sie starten ganz vor der Öffnung und stoßen von Anfang an an die Tonne: Sonst fielen sie durch die Wand und blieben in ihr stecken
	var hull: Array = _shape(e["key"], e["kind"])
	var rim: float = (hull[1] as Transform3D).origin.y + (hull[0] as BoxShape3D).size.y * 0.5
	for k in (how[1] as Array).size():
		var key: String = how[1][k]
		var side := b.global_transform.basis.x * (k - ((how[1] as Array).size() - 1) * 0.5) * 0.45
		var turn := Basis(Vector3.UP, _rng.randf() * TAU)
		var own: Array = _shape(key, FindsChunks.REACTIVE.get(key, FindsChunks.KNOCK.get(key, "light")))
		var half := (own[0] as BoxShape3D).size * 0.5
		var tip := (up * turn).abs()                  # wie weit der Sack entlang der Hochachse der Tonne reicht
		var at := b.global_transform * Vector3(0, maxf(rim, float(how[2])) + 0.03 + tip.dot(half), 0) + side - turn * (own[1] as Transform3D).origin
		at.y = maxf(at.y, ground.height(at.x, at.z) + 0.05)
		var s := spawn(e["cell"], {"id": "", "key": key, "xf": Transform3D(turn, at), "gone": true, "loose": true})
		for o in bodies:
			if is_instance_valid(o["body"]) and o["body"] != s and o.get("from") == b:
				s.add_collision_exception_with(o["body"])
		s.sleeping = false
		s.linear_velocity = push * _rng.randf_range(0.6, 0.95) + up * _rng.randf_range(0.8, 1.8) + side
		s.angular_velocity = Vector3(_rng.randf_range(-3, 3), _rng.randf_range(-2, 2), _rng.randf_range(-3, 3))
		bodies.back()["extra"] = true
		bodies.back()["from"] = b
	spilled += 1


## Ein Sack platzt: zerrissenes Modell, Papier fliegt.
func tear(e: Dictionary) -> void:
	e["torn"] = true
	torn += 1
	var b: PhysProps.PropBody = e["body"]
	((b.get_node("Bild")) as MeshInstance3D).mesh = M.mesh_of("sack_torn")
	audio.play_at("bag", b.global_position, 2.0)
	Events.send("sack_torn", {"pos": b.global_position, "vel": b.linear_velocity})
	draft.global_position = b.global_position + Vector3(0, 0.3, 0)
	draft.restart()
	draft.one_shot = true
	draft.emitting = true


# ---------------------------------------------------------------------------------------------------- Wind

## Papier hinter einem schnellen Auto (das eigene oder das nächste im Verkehr).
func _draft(at: Vector3, speed: Vector3, foot: bool) -> void:
	if draft.one_shot and draft.emitting:
		return
	draft.one_shot = false
	var src := Vector3.INF
	var dir := Vector3.ZERO
	if not foot and speed.length() > B.DRAFT_SPEED:
		src = at
		dir = speed
	else:
		var best := 20.0 * 20.0
		for n in get_tree().get_nodes_in_group("traffic_vehicles"):
			var v := n as Node3D
			if v == null or not v.is_inside_tree():
				continue
			var d := PhysProps._flat_d2(at, v.global_position)
			if d < best:
				var last: Vector3 = v.get_meta("finds_last", v.global_position)
				var sp := (v.global_position - last) / 0.1
				v.set_meta("finds_last", v.global_position)
				if sp.length() > B.DRAFT_SPEED and sp.length() < 40.0:
					best = d
					src = v.global_position
					dir = sp
	draft.emitting = src != Vector3.INF and wet < 0.4 and get_tree().get_first_node_in_group("loose_papers") == null      # Auftrag 69: dann fliegen echte Bögen
	if src != Vector3.INF:
		var d := dir.normalized()
		draft.global_position = Vector3(src.x - d.x * 2.4, src.y + 0.12, src.z - d.z * 2.4)
		draft.direction = (Vector3.UP + d * 0.6).normalized()
		_gust(src - d * 2.0, d * minf(dir.length() * 0.45, 6.0))


func _gust(at: Vector3, push: Vector3) -> void:
	for b in bags:
		var n: Node3D = b["node"]
		if b["placed"] and PhysProps._flat_d2(at, n.global_position) < 9.0:
			b["vel"] += push * 0.35 + Vector3(0, 1.6, 0)
			b["rest"] = 0.0


func _fly(at: Vector3, delta: float) -> void:
	_blow += delta                                                       # eigene Uhr: steht in der Pause still
	var clock := _blow
	var a := GameState.hour / 24.0 * PI + float(GameState.day) * 1.3      # dieselbe Windrichtung wie das Papier im System `life`
	var blow := Vector3(cos(a), 0, sin(a))
	for i in bags.size():
		var b: Dictionary = bags[i]
		var n: WindBag = b["node"]
		var turn: WindBag.Turn = b["turn"]
		turn.step(delta, wind, wet, _rng)
		if not turn.active:
			continue
		if not b["placed"]:
			_place_bag(b, at)
			continue
		if turn.left <= 0.0 or PhysProps._flat_d2(at, n.global_position) > B.BAG_RANGE * B.BAG_RANGE * 2.0:
			var cam := get_viewport().get_camera_3d()
			if cam == null or not cam.is_position_in_frustum(n.global_position) or PhysProps._flat_d2(at, n.global_position) > 1600.0:
				b["placed"] = false                # ausgeweht, und niemand sieht hin
				n.visible = false
				turn.finish(_rng)
				continue
		var gust := maxf(0.0, sin(clock * 0.43 + i * 2.1) * sin(clock * 0.17 + i) + 0.15) * (0.4 + wind * 2.6) * (1.0 - 0.8 * wet)
		var vel: Vector3 = b["vel"]
		var p := n.global_position
		var floor_y := _floor_under(b, p)
		if floor_y < -1.0:
			b["placed"] = false
			continue
		var h := p.y - floor_y
		var lift := gust * 1.5 if h < 1.6 else 0.0
		vel += (blow * gust * 2.4 + Vector3(sin(clock * 1.3 + i * 4.0) * gust * 0.7, lift - 1.15, cos(clock * 1.1 + i) * gust * 0.7)) * delta
		vel -= vel * (0.55 if h > 0.05 else 1.7) * delta
		var q := p + vel * delta
		if ground.inside(q.x, q.z) or ground.track_near(q.x, q.z, 1.6) and h < 0.3 and not ground.track_near(p.x, p.z, 1.6):
			vel = Vector3(-vel.x * 0.4, vel.y, -vel.z * 0.4)
			q = p
		var fy := _floor_under(b, q)
		if fy > -1.0 and q.y < fy + 0.01:
			q.y = fy + 0.012
			vel.y = maxf(0.0, -vel.y * 0.2)
		b["vel"] = vel
		n.global_position = q
		n.flutter(delta, gust * 1.4 + vel.length() * 0.5, q.y - fy, vel)


## Bodenhöhe unter einer Tüte: erst neu nachschlagen, wenn sie sich ein Stück bewegt hat (die Suche geht über viele Dreiecke).
func _floor_under(b: Dictionary, p: Vector3) -> float:
	if PhysProps._flat_d2(p, b.get("floor_at", Vector3.INF)) > 0.0064:
		b["floor_at"] = p
		b["floor"] = ground.height(p.x, p.z)
	return b["floor"]


func _place_bag(b: Dictionary, at: Vector3) -> void:
	b["placed"] = false
	b["floor_at"] = Vector3.INF
	(b["node"] as Node3D).visible = false
	for k in 4:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(9.0, 21.0)
		var x := at.x + cos(a) * d
		var z := at.z + sin(a) * d
		var g := ground.ground(x, z)
		if not (g[1] in ["sidewalk", "plaza", "lawn", "gutter"]) or ground.inside(x, z) or ground.track_near(x, z, 2.0) or ground.is_taken(x, z, 0.2):
			continue
		var cam := get_viewport().get_camera_3d()
		if cam != null and d < 14.0 and not cam.is_position_behind(Vector3(x, float(g[0]), z)):
			continue                       # nicht vor den Augen des Spielers auftauchen
		b["placed"] = true
		b["vel"] = Vector3.ZERO
		(b["node"] as Node3D).global_position = Vector3(x, float(g[0]) + 0.01, z)
		(b["node"] as Node3D).rotation = Vector3(0, _rng.randf() * TAU, 0)
		(b["node"] as Node3D).visible = true
		return
