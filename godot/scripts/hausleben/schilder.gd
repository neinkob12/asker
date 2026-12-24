extends Node3D
## Türschilder (Auftrag 69, docs/hausleben.md): Neben der Tür hängt außen an der Scheibe ein Schild „Offen“, abends dreht es jemand auf „Geschlossen“.
## Kommt keiner dazu, dreht es sich von selbst erst um, wenn der Spieler nicht hinsieht. Man kann es auch selbst umdrehen (E): Dann glauben Passanten es für eine Weile.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")
const SIZE := Vector2(0.30, 0.15)

var signs := {}                          # Laden -> Schild
var forced := {}                         # Laden -> [offen?, bis (Spielstunde)]
var stats := {"turned": 0}
var _sys: HauslebenSystem
var _all: Array = []
var _turn := 0
var _round := 0.75
var _t := 0.0


class Schild extends StaticBody3D:
	var owner_part: Node
	var shop := ""
	var side := 1.0                      # 1 = „Offen“ nach außen, 0 = „Geschlossen“
	var goal := 1.0
	var hired := false
	var wait := 0.0
	var board: Node3D

	func interact_hint(_p: Node) -> String:
		return "E  Schild umdrehen"

	func interact(_p: Node) -> void:
		owner_part.call("by_player", self)


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	for style in 4:                                          # beim Laden bauen, nicht beim ersten Schild
		_mesh(style)


func clear() -> void:
	rest()
	forced.clear()


func rest() -> void:
	for s: Schild in signs.values():
		s.queue_free()
	signs.clear()


func _open(p: Dictionary) -> float:
	var f: Array = forced.get(p["shop"], [])
	if not f.is_empty():
		if _sys.clock() < float(f[1]):
			return f[0]
		forced.erase(p["shop"])
	return 1.0 if _sys.open_at(p["def"], B.SIGN_EARLY * HauslebenSystem.luck(p["shop"], 31)) else 0.0


func pace() -> int:
	return 1 if signs.values().any(func(s: Schild) -> bool: return s.side != s.goal and s.wait <= 0.0) else 8


func tick(delta: float) -> void:
	for s: Schild in signs.values():
		if s.side != s.goal and s.wait <= 0.0 and not s.hired:
			s.side = move_toward(s.side, s.goal, delta * 1.7)
			_pose(s)
	var helfer := _sys.part("helfer")
	if helfer == null:
		return
	if not _sys.allowed("schilder"):
		if not signs.is_empty():
			clear()
		return
	var at := _sys.player_pos()
	_t += delta
	if _all.size() != helfer.places.size():
		_all = helfer.places.values()
	if _all.is_empty():
		return
	var added := 0
	for i in 12:                                     # reihum, alle nach einer Dreiviertelsekunde
		_turn += 1
		if _turn >= _all.size():
			_turn = 0
			_round = _t
			_t = 0.0
		var p: Dictionary = _all[_turn]
		var d: float = (p["xf"] as Transform3D).origin.distance_to(at)
		var id: String = p["shop"]
		if signs.has(id):
			var s: Schild = signs[id]
			if d > B.SIGN_RANGE * 1.4:
				s.queue_free()
				signs.erase(id)
				continue
			_want(s, p)
		elif d < B.SIGN_RANGE and signs.size() < B.SIGN_MAX and added == 0:
			added += 1
			_hang(p)


func _want(s: Schild, p: Dictionary) -> void:
	var goal := _open(p)
	if goal != s.goal:
		s.goal = goal
		s.wait = 0.0 if _sys.jumped else 20.0
		if _sys.jumped:
			s.side = goal
			_pose(s)
			return
		s.hired = _sys.part("helfer").ask("sign", s.shop, {"at": s.global_position, "turn": func() -> void:
			if is_instance_valid(s):
				s.hired = false
				s.wait = 0.0
				_clack(s)})
	elif s.side != s.goal:
		s.wait -= _round
		if s.wait <= 0.0:
			s.hired = false


func _clack(s: Schild) -> void:
	stats["turned"] += 1
	HausTon.at(self, "auslage_ab", s.global_position, -20.0, 8.0)


func by_player(s: Schild) -> void:
	s.goal = 1.0 - s.goal
	s.hired = false
	s.wait = 0.0
	_clack(s)
	forced[s.shop] = [s.goal, _sys.clock() + 1.0]
	Events.send("tuerschild_gedreht", {"shop": s.shop, "open": s.goal > 0.5, "pos": s.global_position})
	var helfer := _sys.part("helfer")
	var p: Dictionary = helfer.places[s.shop]
	if _sys.open_at(p["def"]) and s.goal < 0.5:
		get_tree().create_timer(6.0).timeout.connect(func() -> void:
			if not is_instance_valid(s) or s.goal > 0.5:
				return
			helfer.ask("scold", s.shop, {"text": ["Und ich wunder mich, warum keiner kommt!", "Sehr witzig. Wir haben offen!", "Hände weg von meinem Schild!"][randi() % 3]})
			forced[s.shop] = [1.0, _sys.clock() + 0.2])


## Dreht sich um die Kette: erst weg von der Scheibe, dann herum.
func _pose(s: Schild) -> void:
	var k := 1.0 - s.side
	var out := sin(k * PI)
	s.board.position = Vector3(0, 0, 0.17 * out)
	s.board.rotation = Vector3(0, PI * k, 0.10 * sin(k * TAU))


func _hang(p: Dictionary) -> void:
	var xf: Transform3D = p["xf"]
	var plan: Dictionary = p["plan"]
	var to := RoomPlan.xf(plan)
	var x := float(plan["door_x"])
	var best := INF
	for q: Array in plan.get("spans", []):                    # an die Scheibe gleich neben der Tür
		for e: float in [float(q[0]) + 0.26, float(q[1]) - 0.26]:
			if absf(e - float(plan["door_x"])) < absf(best - float(plan["door_x"])) and float(q[1]) - float(q[0]) > 0.6:
				best = e
	if best == INF:
		return
	x = best
	var local := xf.affine_inverse() * (to * Vector3(x, 0, float(plan["d"]) * 0.5))
	for g: Array in p["solids"]:
		if absf(float(g[0]) - local.x) < float(g[3]) * 0.5 + 0.1 and float(g[4]) > 1.3:
			return
	var s := Schild.new()
	s.owner_part = self
	s.shop = p["shop"]
	s.collision_layer = 1
	s.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(SIZE.x, SIZE.y + 0.05, 0.03)
	cs.shape = box
	s.add_child(cs)
	s.board = Node3D.new()
	var mi := MeshInstance3D.new()
	var style := int(HauslebenSystem.luck(p["shop"], 32) * 4.0) % 4
	mi.mesh = _mesh(style)
	mi.visibility_range_end = 26.0
	s.board.add_child(mi)
	s.add_child(s.board)
	add_child(s)
	s.global_transform = xf * Transform3D(Basis.IDENTITY, Vector3(local.x, 1.52, _glass(p)))
	s.goal = _open(p)
	s.side = s.goal
	_pose(s)
	signs[s.shop] = s


## Abstand der Scheibe von der Wandlinie (m).
func _glass(_p: Dictionary) -> float:
	return 0.045


static var _meshes := {}
static var _mat: StandardMaterial3D


## Brettchen mit runden Ecken, beidseitig bedruckt, dazu Schnur und Haken.
static func _mesh(style: int) -> ArrayMesh:
	if _meshes.has(style):
		return _meshes[style]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector2] = []
	for c in 4:
		var mid := Vector2((SIZE.x * 0.5 - 0.016) * [1, -1, -1, 1][c], (SIZE.y * 0.5 - 0.016) * [1, 1, -1, -1][c])
		for k in 4:
			var a := (c + k / 3.0) * PI * 0.5
			ring.append(mid + Vector2(cos(a), sin(a)) * 0.016)
	for f: float in [1.0, -1.0]:
		for i in range(1, ring.size() - 1):
			for j: int in ([0, i + 1, i] if f > 0.0 else [0, i, i + 1]):
				var q := ring[j]
				var u := q.x * f / SIZE.x + 0.5
				st.set_normal(Vector3(0, 0, f))
				st.set_uv(Vector2((u + (0.0 if f > 0.0 else 1.0)) * 0.5, (0.5 - q.y / SIZE.y + style) * 0.25))
				st.set_color(Color.WHITE)
				st.add_vertex(Vector3(q.x, q.y, 0.004 * f))
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var n := Vector3(a.y - b.y, b.x - a.x, 0).normalized() * -1.0
		for v: Vector3 in [Vector3(a.x, a.y, 0.004), Vector3(b.x, b.y, -0.004), Vector3(b.x, b.y, 0.004), Vector3(a.x, a.y, 0.004), Vector3(a.x, a.y, -0.004), Vector3(b.x, b.y, -0.004)]:
			st.set_normal(n)
			st.set_uv(Vector2(0.004, (style + 0.5) * 0.25))
			st.add_vertex(v)
	for e: float in [-1.0, 1.0]:                             # Schnur
		var from := Vector3(e * 0.11, SIZE.y * 0.5 - 0.008, 0)
		var to := Vector3(0, SIZE.y * 0.5 + 0.075, 0)
		for k in 3:
			var o := Vector3(cos(k * TAU / 3), sin(k * TAU / 3), 1) * 0.0014
			var o2 := Vector3(cos((k + 1) * TAU / 3), sin((k + 1) * TAU / 3), 1) * 0.0014
			for v: Vector3 in [from + o, to + o, to + o2, from + o, to + o2, from + o2]:
				st.set_normal(Vector3(0, 0, 1))
				st.set_uv(Vector2(0.10, 0.12))
				st.add_vertex(v)
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_texture = load("res://assets/hausleben/tuerschilder.png")
		_mat.roughness = 0.5
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(_mat)
	_meshes[style] = st.commit()
	return _meshes[style]


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Hausleben", "Türschild umdrehen (nächster Laden)", func() -> String:
		var best: Schild = null
		for s: Schild in signs.values():
			if best == null or s.global_position.distance_to(_sys.player_pos()) < best.global_position.distance_to(_sys.player_pos()):
				best = s
		if best == null:
			return "Kein Laden in der Nähe"
		by_player(best)
		return "Schild zeigt jetzt „%s“" % ("Offen" if best.goal > 0.5 else "Geschlossen"))
