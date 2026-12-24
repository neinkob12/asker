class_name Papers
extends Node3D
## Papier im Wind (Auftrag 69, docs/loses.md, „Papier“): Flyer, Zeitungen, Bons, Laub … auf der ganzen Karte. Jeder Bogen liegt, hebt in einer Bö
## oder im Sog eines Autos ab, taumelt wie ein echtes Blatt, bleibt an Zaun, Wand oder Scheibe hängen, fährt am Auto mit, wird im Regen schwer und
## klebt. Verteilt wird fest aus Tag und Ort, gerechnet nur, was sich bewegt; gezeichnet alles in einem Zug.

const B := preload("res://scripts/loses/loses_balance.gd")
const SCAN_PARTS := 12                   # die Liegenden werden über so viele Schritte verteilt befragt
const MASK := 1 | 4
const G := 9.81

var sheets: Array[PaperSheet] = []
var awake: Array[PaperSheet] = []        # FLIES, SETTLES, RIDES, HANGS
var stats := {"lifted": 0, "hung": 0, "rode": 0, "stuck": 0, "settled": 0, "blown_off": 0, "stepped": 0}
var spread_on := true                    # selbst verteilen (Bildskripte schalten es ab)
var mm: MultiMesh
var _sys: Node
var _air: Node
var _mat: ShaderMaterial
var _free: Array[int] = []
var _filled := {}                        # Feld → true
var _todo: Array = []                    # [Ort (y offen), Art, Zufall]
var _cells: Array[Vector2i] = []        # Felder, die noch gewürfelt werden
var _doors := {}                         # Feld → [Vector3] Ladentüren (erst beim ersten Bedarf gelesen)
var _posts := {}                         # Feld → [Vector3] Laternen, Schilder und Säulen
var _dice := RandomNumberGenerator.new()
var _part := 0
var _here := Vector2i(999999, 0)
var _day := -1
var _first := true
var _riding := 0
var _rng := RandomNumberGenerator.new()
var _weights := {}                       # "share" / "road" → [[Art, Summe]]
var _query := PhysicsRayQueryParameters3D.new()
var _step_n := 0


func setup(sys: Node) -> void:
	_sys = sys
	add_to_group("loose_papers")
	_air = sys.get("parts").get("air")
	_rng.seed = 6902
	var count := int(B.PAPER_MAX[0])
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = _grid(5, 7)
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -60, 0)))
		_free.append(count - 1 - i)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/loses_papier.gdshader")
	_mat.set_shader_parameter("bogen", load("res://assets/loses/papier.png"))
	var inst := MultiMeshInstance3D.new()
	inst.name = "Boegen"
	inst.multimesh = mm
	inst.material_override = _mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-3000, -60, -3000), Vector3(6000, 200, 6000))
	add_child(inst)
	var world: Variant = _sys.get("game").get("world")
	if world != null:
		for q: Dictionary in (world.get("placement") as Dictionary).get("props", []):
			if String(q["model"]) in ["lantern", "sign_square", "sign_round", "sign_triangle", "column"]:
				var c := Vector2i(floori(float(q["x"]) / B.CELL), floori(-float(q["y"]) / B.CELL))
				if not _posts.has(c):
					_posts[c] = []
				(_posts[c] as Array).append(Vector3(float(q["x"]), 0.0, -float(q["y"])))
	for what: String in ["share", "road"]:
		var sum := 0.0
		var list: Array = []
		for k: String in B.PAPER:
			sum += float(B.PAPER[k][what])
			list.append([k, sum])
		_weights[what] = list
	_query.collision_mask = MASK
	_query.hit_back_faces = false
	var ev := get_node("/root/Events")
	ev.call("on", "vehicle_exploded", _on_exploded)
	ev.call("on", "pole_broken", _on_pole)
	ev.call("on", "street_swept", _on_swept)


func _exit_tree() -> void:
	var ev := get_node_or_null("/root/Events")
	if ev != null and _sys != null:
		ev.call("off", "vehicle_exploded", _on_exploded)
		ev.call("off", "pole_broken", _on_pole)
		ev.call("off", "street_swept", _on_swept)


static func _grid(nx: int, nz: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for z in nz + 1:
		for x in nx + 1:
			v.append(Vector3(float(x) / nx - 0.5, 0, float(z) / nz - 0.5))
	for z in nz:
		for x in nx:
			var a := z * (nx + 1) + x
			idx.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var nrm := PackedVector3Array()
	nrm.resize(v.size())
	nrm.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = nrm
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ================================================================================================ Anlegen und Wegräumen

func limit() -> int:
	return int(B.PAPER_MAX[LosesSystem.level() - 1])


## Ein neuer Bogen, zunächst liegend. null, wenn alle Plätze voll sind und keiner frei wird.
func make(kind: String, at: Vector3, chance := -1.0) -> PaperSheet:
	if _free.is_empty() or sheets.size() >= limit():
		if not _make_room():
			return null
	var s := PaperSheet.new()
	s.slot = _free.pop_back()
	s.kind = kind
	s.data = B.PAPER[kind]
	s.seed_ = _rng.randf() if chance < 0.0 else chance
	var fronts: Array = s.data["front"]
	s.cell = fronts[int(s.seed_ * 997.0) % fronts.size()]
	s.back = s.cell if int(s.data["back"]) < 0 else int(s.data["back"])
	s.heavy = float(s.data["heavy"]) * (0.72 + 0.6 * s.seed_)
	s.pos = at
	s.wet = float(_air.get("wet")) if _air != null else 0.0
	s.goal = _flat(Vector3.UP, s.seed_ * 811.0)
	s.basis = s.goal
	s.curl = (fposmod(s.seed_ * 13.7, 1.0) - 0.35) * 0.16
	sheets.append(s)
	_write(s)
	return s


## Platz schaffen: der am weitesten entfernte Bogen, der liegt und niemandem gehört.
func _make_room() -> bool:
	var me: Vector3 = _sys.call("player_pos")
	var worst: PaperSheet = null
	var far := 9.0 * 9.0
	for s in sheets:
		if s.state != PaperSheet.LIES or s.guard > 0.0 or s.held:
			continue
		var d := s.pos.distance_squared_to(me)
		if d > far:
			far = d
			worst = s
	if worst == null:
		return false
	remove(worst)
	return true


func remove(s: PaperSheet) -> void:
	if s.slot < 0:
		return
	mm.set_instance_transform(s.slot, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -60, 0)))
	_free.append(s.slot)
	s.slot = -1
	if s.state == PaperSheet.RIDES:
		_riding -= 1
	awake.erase(s)
	sheets.erase(s)


func clear() -> void:
	for s in sheets.duplicate():
		remove(s)
	awake.clear()
	_filled.clear()
	_todo.clear()
	_cells.clear()
	_riding = 0
	_first = true
	_here = Vector2i(999999, 0)


## Bögen, die sofort fliegen (aus einer Tüte, von der Wand gerissen, aus der Hand geworfen).
func scatter(kind: String, at: Vector3, vel: Vector3, count := 1, spread := 1.5) -> Array:
	var out: Array = []
	for i in count:
		var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 1), _rng.randf_range(-1, 1))
		var s := make(kind, at + off * minf(0.05 * count, 0.25))
		if s == null:
			break
		s.basis = Basis(Vector3(_rng.randf() - 0.5, _rng.randf() - 0.5, _rng.randf() - 0.5).normalized(), _rng.randf() * TAU)
		s.vel = vel + off * spread
		s.spin = off * 9.0
		s.guard = 40.0
		_wake(s, PaperSheet.FLIES)
		out.append(s)
	return out


# ================================================================================================ Verteilung

func _pick(what: String, r: float) -> String:
	var list: Array = _weights[what]
	var want := r * float(list[-1][1])
	for e: Array in list:
		if want <= float(e[1]):
			return e[0]
	return "flyer"


## Felder in Reichweite, die noch leer sind, bekommen ihre Bögen. Was wo liegt, steht fest für Tag und Feld.
func _plan(me: Vector3) -> void:
	var gs := get_node("/root/GameState")
	if int(gs.get("day")) != _day:
		_day = int(gs.get("day"))
	var here := Vector2i(floori(me.x / B.CELL), floori(me.z / B.CELL))
	if here == _here:
		return
	_here = here
	var reach := ceili(B.PAPER_RANGE / B.CELL)
	for c: Vector2i in _filled.keys():
		if maxi(absi(c.x - here.x), absi(c.y - here.y)) > reach + 1:
			_filled.erase(c)
	for ring in range(0, reach + 1):
		for x in range(here.x - ring, here.x + ring + 1):
			for z in range(here.y - ring, here.y + ring + 1):
				if maxi(absi(x - here.x), absi(z - here.y)) != ring or _filled.has(Vector2i(x, z)):
					continue
				_filled[Vector2i(x, z)] = true
				_cells.append(Vector2i(x, z))


## Ein paar Felder je Schritt würfeln, damit ein Schritt über die Feldgrenze keine Spitze gibt.
func _roll_cells(me: Vector3) -> void:
	for n in mini(8, _cells.size()):
		var c: Vector2i = _cells.pop_front()
		_dice.seed = hash([c.x, c.y, _day, 6903])
		for i in _dice.rand_weighted(PackedFloat32Array([2.2, 2.8, 2.6, 1.3, 0.7])):
			_todo.append([Vector3((c.x + _dice.randf()) * B.CELL, me.y, (c.y + _dice.randf()) * B.CELL), _dice.randf(), _dice.randf(), _dice.randf()])


func _ground() -> Object:
	var systems: Variant = _sys.get("game").get("systems")
	var f: Variant = (systems as Dictionary).get("finds") if systems is Dictionary else null
	return f.get("ground") if f != null and bool(f.get("ready_to_run")) else null


func _lay_next(me: Vector3) -> void:
	var tries := B.FIRST_FILL if _first else 2
	var g := _ground()
	while tries > 0 and not _todo.is_empty():
		tries -= 1
		var e: Array = _todo.pop_front()
		if sheets.size() >= limit():
			_todo.clear()
			break
		var p: Vector3 = e[0]
		if absf(p.x - me.x) > B.PAPER_RANGE + B.CELL or absf(p.z - me.z) > B.PAPER_RANGE + B.CELL:
			continue
		var what := "share"
		if g != null:
			# Papier sammelt sich am Bordstein und an Hauswänden: die Hälfte rückt dorthin
			var c: Vector2i = FindsGround.cell_of(p)
			var side := float(e[3])
			if float(e[1]) < B.HANG_SHARE and _hung_now() < B.HANG_LAID and _hang_up(p, c, side, e, me):
				continue
			if side < 0.34 and g.curbs.has(c):
				var list: Array = g.curbs[c]
				var k: Array = list[int(float(e[1]) * 9973.0) % list.size()]
				p = (k[0] as Vector3) + (k[1] as Vector3) * (0.12 + 0.3 * float(e[2]))
			elif side < 0.6 and g.walls.has(c):
				var list: Array = g.walls[c]
				var k: Array = list[int(float(e[1]) * 9973.0) % list.size()]
				p = (k[0] as Vector3) + (k[1] as Vector3) * (0.1 + 0.35 * float(e[2]))
			if g.closed(p.x, p.z):
				continue
			var kind: String = g.ground(p.x, p.z)[1]
			if kind == "" or kind in ["rail", "groove", "water"]:
				continue
			what = "share" if kind in ["sidewalk", "plaza", "platform", "curb"] else "road"
			if what == "road" and side > 0.75:
				continue
		_query.from = Vector3(p.x, me.y + 2.4, p.z)
		_query.to = Vector3(p.x, me.y - 5.0, p.z)
		_query.collision_mask = 1
		var hit := get_world_3d().direct_space_state.intersect_ray(_query)
		_query.collision_mask = MASK
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.8:
			continue
		var s := make(_pick(what, float(e[1])), (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.008, float(e[2]))
		if s == null:
			break
		s.n = hit["normal"]
		s.goal = _flat(s.n, s.seed_ * 811.0)
		s.basis = s.goal
		_write(s)
	if _todo.is_empty() and _cells.is_empty():
		_first = false


func _at_front(p: Vector3) -> bool:
	if _doors.is_empty():
		_doors[Vector2i(999999, 0)] = []
		var systems: Variant = _sys.get("game").get("systems")
		var shops: Variant = (systems as Dictionary).get("shops") if systems is Dictionary else null
		if shops != null and shops.has_method("all_shops"):
			for shop: Object in shops.call("all_shops"):
				var d: Variant = shop.get("door_pos")
				if d is Vector3:
					var k := Vector2i(floori(d.x / B.CELL), floori(d.z / B.CELL))
					if not _doors.has(k):
						_doors[k] = []
					(_doors[k] as Array).append(d)
	var c := Vector2i(floori(p.x / B.CELL), floori(p.z / B.CELL))
	for x in range(c.x - 1, c.x + 2):
		for z in range(c.y - 1, c.y + 2):
			for d: Vector3 in _doors.get(Vector2i(x, z), []):
				if p.y < d.y + 4.0 and Vector2(d.x - p.x, d.z - p.z).length_squared() < B.HANG_FRONT * B.HANG_FRONT:
					return true
	return false


func _hung_now() -> int:
	var n := 0
	for s in awake:
		if s.state == PaperSheet.HANGS:
			n += 1
	return n


## Ein Bogen, der schon hängt: an der Hauswand oder, vom Wind herangedrückt, an einem Mast. false, wenn dort nichts ist.
func _hang_up(p: Vector3, c: Vector2i, side: float, e: Array, me: Vector3) -> bool:
	var from := Vector3.ZERO
	var dir := Vector3.ZERO
	var high := lerpf(B.HANG_HEIGHT.x, B.HANG_HEIGHT.y, float(e[2]))
	var g := _ground()
	if side < 0.45:
		var posts: Array = _posts.get(Vector2i(floori(p.x / B.CELL), floori(p.z / B.CELL)), [])
		if posts.is_empty():
			return false
		var post: Vector3 = posts[int(side * 9973.0) % posts.size()]
		dir = Vector3(cos(side * 41.0), 0, sin(side * 41.0))
		from = Vector3(post.x, me.y - 1.0, post.z) - dir * 0.7 + Vector3(0, minf(high, 1.9), 0)
	elif g.walls.has(c):
		var list: Array = g.walls[c]
		var k: Array = list[int(float(e[1]) * 9973.0) % list.size()]
		dir = -(k[1] as Vector3)
		from = (k[0] as Vector3) - dir * 0.6 + Vector3(0, high, 0)
	else:
		return false
	_query.from = from
	_query.to = from + dir * 1.1
	_query.collision_mask = 1
	var hit := get_world_3d().direct_space_state.intersect_ray(_query)
	_query.collision_mask = MASK
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.3 or side >= 0.45 and _at_front(hit["position"]):
		return false
	var s := make(["flyer", "zeitung", "bon"][int(float(e[2]) * 997.0) % 3], (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.012, float(e[2]))
	if s == null:
		return false
	s.n = hit["normal"]
	s.goal = _flat(s.n, atan2(1.0, 0.0) + (s.seed_ - 0.5) * 1.6)
	s.basis = s.goal
	s.curl = 0.10
	_wake(s, PaperSheet.HANGS)
	s.left = lerpf(B.HANG_LONG.x, B.HANG_LONG.y, float(e[2]))
	stats["hung"] += 1
	_write(s)
	return true


static func _flat(normal: Vector3, turn: float) -> Basis:
	var x := normal.cross(Vector3.FORWARD if absf(normal.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(x, normal, x.cross(normal)).rotated(normal, turn)


# ================================================================================================ Rechnen

func step(delta: float) -> void:
	var me: Vector3 = _sys.call("player_pos")
	_step_n += 1
	if spread_on and me.y > -3.0:
		_plan(me)
		_roll_cells(me)
		_lay_next(me)
	var rain := float(_air.get("rain")) if _air != null else 0.0
	_part = (_part + 1) % SCAN_PARTS
	_look(me, rain, delta * SCAN_PARTS)
	for i in range(awake.size() - 1, -1, -1):
		if i >= awake.size():
			continue
		var s := awake[i]
		if s.held:
			continue
		match s.state:
			PaperSheet.FLIES:
				var far := s.pos.distance_squared_to(me) > B.FAR_STEP * B.FAR_STEP
				if far and (_step_n + s.slot) % 2 == 0:
					continue
				_fly(s, delta * (2.0 if far else 1.0))
			PaperSheet.SETTLES:
				s.left -= delta
				s.basis = s.basis.slerp(s.goal, 1.0 - exp(-14.0 * delta)).orthonormalized()
				s.flut = maxf(s.flut - 4.0 * delta, 0.0)
				if s.left <= 0.0:
					s.basis = s.goal
					_sleep(s)
			PaperSheet.HANGS:
				_hang(s, delta)
			PaperSheet.RIDES:
				_ride(s, delta)


## Die Liegenden, reihum: Nässe, zu weit weg, hebt der Wind ihn ab? Wer drüberläuft, tritt ihn platt.
func _look(me: Vector3, rain: float, dt: float) -> void:
	var out := (B.PAPER_RANGE + B.CELL * 2.0) * (B.PAPER_RANGE + B.CELL * 2.0)
	var flying := 0
	for s in awake:
		if s.state == PaperSheet.FLIES:
			flying += 1
	var room := flying < int(B.AWAKE_MAX[LosesSystem.level() - 1])
	var i := _part
	while i < sheets.size():
		var s := sheets[i]
		i += SCAN_PARTS
		s.guard = maxf(s.guard - dt, 0.0)
		s.wet = clampf(s.wet + (B.WET_UP * rain if rain > 0.05 else -B.WET_DOWN) * dt, 0.0, 1.0)
		var d2 := s.pos.distance_squared_to(me)
		if d2 > out:
			if s.state != PaperSheet.RIDES or d2 > out * 4.0:
				remove(s)
			continue
		if s.state != PaperSheet.LIES or s.held:
			continue
		if rain > 0.05:
			_write(s)
		if not room or s.wet > B.WET_STICK or _air == null:
			continue
		var v: Vector3 = _air.flow(s.pos, true)
		var need := B.LIFT_SPEED * s.heavy * (1.0 + B.WET_HEAVY * s.wet)
		var flat2 := v.x * v.x + v.z * v.z + 3.0 * v.y * v.y
		if flat2 > need * need:
			var w := sqrt(flat2)
			s.vel = v * 0.45 + Vector3(0, 0.7 + 0.17 * w + _rng.randf() * 0.8, 0)
			s.spin = Vector3(_rng.randfn(), _rng.randfn() * 0.6, _rng.randfn()) * 3.0
			_wake(s, PaperSheet.FLIES)
			stats["lifted"] += 1
			if d2 < 100.0:
				_sys.get("audio").play_at(String(s.data["sound"]), s.pos, -8.0)


func _wake(s: PaperSheet, state: int) -> void:
	if s.state == PaperSheet.LIES or not awake.has(s):
		awake.append(s)
	s.state = state
	s.age = 0.0


func _sleep(s: PaperSheet) -> void:
	s.state = PaperSheet.LIES
	s.vel = Vector3.ZERO
	s.flut = 0.0
	awake.erase(s)
	stats["settled"] += 1
	if s.wet > B.WET_STICK:
		stats["stuck"] += 1
	_write(s)


## Ein Blatt in der Luft: quer zur Fläche bremst die Luft stark, längs kaum. Schräg angeströmt dreht es sich quer und schießt darüber hinaus,
## daraus entsteht das Taumeln und Schaukeln von selbst.
func _fly(s: PaperSheet, dt: float) -> void:
	s.age += dt
	var air: Vector3 = _air.flow(s.pos) if _air != null else Vector3.ZERO
	var up := s.basis.y
	var u := air - s.vel
	var sp := u.length()
	var fall := B.FALL * float(s.data["fall"]) * (1.0 + 1.6 * s.wet)
	var across := u.dot(up)
	var a := G / (fall * fall)
	s.vel += up * (across * (1.0 - exp(-a * absf(across) * dt)))
	s.vel += (u - up * across) * (1.0 - exp(-0.55 * sp * dt))
	s.vel.y -= G * dt
	if sp > 0.05:
		var side := up.cross(u) / sp
		s.spin += side * (B.SPIN * signf(across) * minf(sp, 9.0) * dt)
		s.spin += Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * (minf(sp, 8.0) * 0.55 * sqrt(dt))
	s.spin *= exp(-B.SPIN_DAMP * dt)
	s.spin = s.spin.limit_length(13.0)
	var w := s.spin.length()
	if w > 0.01:
		s.basis = s.basis.rotated(s.spin / w, w * dt).orthonormalized()
	s.flut = lerpf(s.flut, clampf(sp / 7.0, 0.0, 1.0), 1.0 - exp(-5.0 * dt))
	s.curl = lerpf(s.curl, clampf(-across * 0.12, -0.45, 0.45), 1.0 - exp(-4.0 * dt))
	var way := s.vel * dt
	var ln := way.length()
	if ln < 0.0001:
		return
	_query.from = s.pos
	_query.to = s.pos + way * (1.0 + 0.05 / ln)
	var hit := get_world_3d().direct_space_state.intersect_ray(_query)
	if hit.is_empty():
		s.pos += way
		if s.pos.y < -6.0 and s.pos.y < float((_sys.call("player_pos") as Vector3).y) - 8.0:
			remove(s)                                  # in den Rhein geweht
		return
	_touch(s, hit, air, dt)


func _touch(s: PaperSheet, hit: Dictionary, air: Vector3, dt: float) -> void:
	var hn: Vector3 = hit["normal"]
	var body: Object = hit["collider"]
	s.pos = (hit["position"] as Vector3) + hn * 0.012
	var on_car := body is CollisionObject3D and (body as CollisionObject3D).collision_layer & 4 != 0
	if on_car and _riding < B.RIDE_MAX and s.age > 0.15 and _rng.randf() < 0.55:
		_board(s, body as Node3D, hn)
		return
	if hn.y > 0.6 and not on_car:
		var low := air * B.GROUND_DRAG
		var need := B.LIFT_SPEED * s.heavy * (1.0 + B.WET_HEAVY * s.wet) * 0.72
		s.vel = s.vel.slide(hn) * exp(-6.0 * dt)
		s.vel.y = maxf(s.vel.y, 0.0)
		if Vector2(low.x, low.z).length() < need or s.wet > B.WET_STICK or s.age > 25.0:
			if Vector2(s.vel.x, s.vel.z).length() < B.SETTLE_SPEED + 1.2 or s.wet > B.WET_STICK:
				_lay_down(s, hn)
				return
			s.vel *= exp(-9.0 * dt)
			s.spin *= 0.8
		else:                                          # rutscht und überschlägt sich am Boden entlang
			s.vel += Vector3(low.x, 0, low.z) * (3.0 * dt) + Vector3(0, 0.25 + _rng.randf() * 0.9, 0)
			s.spin += hn.cross(low) * 0.6
		return
	var push := -air.dot(hn)
	if absf(hn.y) < 0.6 and awake.size() < B.AWAKE_ALL and _rng.randf() < (B.HANG_CATCH if push > B.HANG_WIND else 0.12) + 0.5 * s.wet and not on_car and not _at_front(s.pos):
		s.state = PaperSheet.HANGS
		s.n = hn
		s.left = _rng.randf_range(B.HANG_TIME.x, B.HANG_TIME.y) * (1.0 + 3.0 * s.wet)
		s.goal = _flat(hn, atan2(s.basis.x.y, 1.0) + s.seed_ * TAU)
		s.vel = Vector3.ZERO
		s.spin = Vector3.ZERO
		s.curl = 0.10
		stats["hung"] += 1
		_sound(s, -10.0)
		return
	s.vel = s.vel.slide(hn) * 0.6 + hn * 0.15
	if push > 0.0 and absf(hn.y) < 0.6 and not on_car:            # der Wind staut sich vor der Wand und weicht nach oben aus
		s.vel.y = maxf(s.vel.y, minf(push * B.HANG_RISE, 5.0))
	s.spin += hn.cross(s.vel) * 0.4


func _lay_down(s: PaperSheet, hn: Vector3) -> void:
	s.state = PaperSheet.SETTLES
	s.left = 0.35
	s.n = hn
	# auf die Seite fallen, die näher liegt, die Drehung um die Hochachse bleibt
	var up := hn if s.basis.y.dot(hn) >= 0.0 else -hn
	var x := (s.basis.x - up * s.basis.x.dot(up))
	x = x.normalized() if x.length() > 0.1 else up.cross(Vector3.FORWARD).normalized()
	s.goal = Basis(x, up, x.cross(up))
	s.curl = (fposmod(s.seed_ * 13.7, 1.0) - 0.35) * 0.16
	s.vel = Vector3.ZERO
	s.pos += hn * (-0.004 + 0.004 * s.seed_)
	_sound(s, -12.0)


func _sound(s: PaperSheet, db: float) -> void:
	if s.pos.distance_squared_to(_sys.call("player_pos")) < 64.0:
		_sys.get("audio").play_at(String(s.data["sound"]), s.pos, db)


## Am Zaun, am Mast, an der Wand: Der Wind drückt es an, es zittert; lässt er nach, rutscht es ab und fällt.
func _hang(s: PaperSheet, dt: float) -> void:
	s.basis = s.basis.slerp(s.goal, 1.0 - exp(-10.0 * dt)).orthonormalized()
	if (_step_n + s.slot) % 6 != 0:
		return
	var push := B.HANG_WIND
	if _air != null:
		push = -(_air.flow(s.pos) as Vector3).dot(s.n)
	s.flut = lerpf(s.flut, clampf(0.25 + push / 9.0, 0.1, 0.9) * (1.0 - s.wet), 0.3)
	s.left -= dt * 6.0 * (1.0 if push > B.HANG_WIND * 0.6 else 3.0) * (0.15 if s.wet > B.WET_STICK else 1.0)
	if s.left <= 0.0 or push < -2.5:
		s.state = PaperSheet.FLIES
		s.age = 0.5
		s.vel = s.n * 0.35
		s.pos += s.n * 0.03


## Klebt an Scheibe, Kühler oder Reifen und fährt mit, bis der Fahrtwind es holt oder der Wagen steht.
func _board(s: PaperSheet, body: Node3D, hn: Vector3) -> void:
	s.state = PaperSheet.RIDES
	s.host = body.get_instance_id()
	s.n = hn
	s.left = _rng.randf_range(B.RIDE_TIME.x, B.RIDE_TIME.y) * (1.0 + 2.0 * s.wet)
	s.goal = _flat(hn, s.seed_ * TAU)
	s.basis = s.goal
	s.local = body.global_transform.affine_inverse() * Transform3D(s.goal, s.pos)
	s.curl = 0.06
	s.guard = 20.0
	s.vel = Vector3.ZERO
	_riding += 1
	stats["rode"] += 1


func _ride(s: PaperSheet, dt: float) -> void:
	var body := instance_from_id(s.host) as Node3D if is_instance_id_valid(s.host) else null
	if body == null or not body.is_inside_tree():
		_riding -= 1
		s.state = PaperSheet.FLIES
		return
	var xf := body.global_transform * s.local
	s.vel = s.vel.lerp((xf.origin - s.pos) / maxf(dt, 0.001), 0.3)
	s.pos = xf.origin
	s.basis = xf.basis.orthonormalized()
	var sp := s.vel.length()
	s.flut = lerpf(s.flut, clampf(sp / 14.0, 0.0, 1.0) * (1.0 - s.wet), 0.1)
	s.left -= dt * (1.0 if sp > 3.0 or s.wet > B.WET_STICK else (0.35 if s.n.y > 0.75 else 2.0))
	if s.left <= 0.0:
		_riding -= 1
		s.state = PaperSheet.FLIES
		s.age = 0.0
		s.vel = s.vel.limit_length(18.0) * 0.8 + Vector3(0, 1.2, 0) + (body.global_transform.basis * s.local.basis.y) * 0.6
		s.pos += s.basis.y * 0.12
		stats["blown_off"] += 1


# ================================================================================================ Bild

func tick(_delta: float) -> void:
	var ahead := Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	for s in awake:
		if s.held:
			continue
		if s.state == PaperSheet.RIDES and is_instance_id_valid(s.host):
			var xf := (instance_from_id(s.host) as Node3D).global_transform * s.local
			_write(s, xf.origin, xf.basis.orthonormalized())
		else:
			_write(s, s.pos + s.vel * ahead if s.state == PaperSheet.FLIES else s.pos, s.basis)


func _write(s: PaperSheet, at := Vector3.INF, turned := Basis.IDENTITY) -> void:
	if s.slot < 0:
		return
	if at == Vector3.INF:
		at = s.pos
		turned = s.basis
	var size: Vector2 = s.data["size"]
	mm.set_instance_transform(s.slot, Transform3D(Basis(turned.x * size.x, turned.y, turned.z * size.y), at))
	mm.set_instance_custom_data(s.slot, Color(s.cell, s.curl, s.flut, s.wet))
	var lies := s.state == PaperSheet.LIES or s.state == PaperSheet.SETTLES
	mm.set_instance_color(s.slot, Color(s.seed_, s.back / 32.0, 1.0 if lies else 0.0, float(s.data["stiff"])))


# ================================================================================================ Von außen

## Der nächste liegende Bogen im Umkreis (für die E-Taste), oder null.
func nearest(at: Vector3, r: float, kinds: Array = []) -> PaperSheet:
	var best: PaperSheet = null
	var bd := r * r
	for s in sheets:
		if s.state == PaperSheet.RIDES or s.held or (not kinds.is_empty() and not kinds.has(s.kind)):
			continue
		var d := s.pos.distance_squared_to(at)
		if d < bd:
			bd = d
			best = s
	return best


## Das Blatt, auf das jemand genau schaut (höchstens 2,2 m weit weg).
func looked_at(eye: Vector3, dir: Vector3) -> PaperSheet:
	var best: PaperSheet = null
	var score := 0.2
	for s in sheets:
		if s.held or s.kind == "laub" or s.kind == "asche" or s.pos.distance_squared_to(eye) > 4.84:
			continue
		var to := s.pos - eye
		var along := dir.dot(to)
		if along <= 0.0:
			continue
		var off := (to - dir * along).length() - (0.05 if s.value > 0 else 0.0)
		if off < score:
			score = off
			best = s
	return best


func sweep(at: Vector3, r: float) -> int:
	var n := 0
	for s in sheets.duplicate():
		if (s as PaperSheet).pos.distance_squared_to(at) < r * r and (s as PaperSheet).value == 0:
			remove(s)
			n += 1
	return n


func _on_swept(d: Dictionary) -> void:
	if d.get("pos") is Vector3:
		sweep(d["pos"], float(d.get("radius", 2.5)))


func _on_exploded(d: Dictionary) -> void:
	if d.get("pos") is Vector3 and (d["pos"] as Vector3).distance_to(_sys.call("player_pos")) < 60.0:
		scatter("asche", (d["pos"] as Vector3) + Vector3(0, 1.4, 0), Vector3(0, 7.5, 0), 12, 4.5)


func _on_pole(d: Dictionary) -> void:
	if String(d.get("kind", "")).begins_with("litter") and d.get("pos") is Vector3:
		for k: String in ["serviette", "bon", "flyer", "baecker"]:
			scatter(k, (d["pos"] as Vector3) + Vector3(0, 0.7, 0), Vector3(0, 2.0, 0), 2, 1.8)


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Lose Dinge", "Eine Handvoll Papier in die Luft", func() -> String:
		var pl := _sys.get("game").get("player") as Node3D
		var at := pl.global_position - pl.global_transform.basis.z * 1.4 + Vector3(0, 1.7, 0)
		for k: String in ["flyer", "zeitung", "bon", "serviette", "laub"]:
			scatter(k, at, Vector3(0, 2.4, 0), 4, 1.6)
		return "Papier fliegt")
