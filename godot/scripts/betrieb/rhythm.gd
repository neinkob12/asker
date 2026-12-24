extends Node3D
## Rhythmus der Woche (Auftrag 69, docs/betrieb.md): Sonntags leer mit Glockengeläut, Freitagabend voll, nachts kaum jemand. Dazu Feste aus `FESTIVALS`: am
## Spieltag Schals und Fähnchen in den Farben des erfundenen Vereins, Jubel aus den Kneipen bei Toren, nach einem Sieg Hupkonzert.

const B := preload("res://scripts/betrieb/betrieb_balance.gd")
const NEAR := 45.0
const RING_AT := 9.75                    # Sonntag: Geläut vor der Messe
const RING_TIME := 42.0

var sys: BetriebSystem
var stats := {"scarves": 0, "flags": 0, "goals": 0, "peals": 0, "honks": 0}
var cars := 1.0
var crowd := 1.0
var fest := ""                           # Schlüssel des laufenden Festes
var forced := ""                         # aus dem Testmenü
var score := [0, 0]
var _t := 0.0
var _scarves := {}                       # Pedestrian -> BoneAttachment3D
var _flags := {}                         # TrafficVeh -> Node3D
var _scarf_mesh: Mesh
var _scarf_mat: ShaderMaterial
var _flag_mat: ShaderMaterial
var _goals: Array = []                   # Uhrzeiten der Tore [Stunde, wer]
var _goals_day := -1
var _peal := 0.0
var _peal_day := -1
var _peal_next := 0.0
var _bell: AudioStreamPlayer3D
var _said := false


func setup(s: BetriebSystem) -> void:
	sys = s
	_scarf_mat = ShaderMaterial.new()
	_scarf_mat.shader = preload("res://shaders/betrieb_schal.gdshader")
	_flag_mat = _scarf_mat.duplicate() as ShaderMaterial
	_flag_mat.set_shader_parameter("weht", 1.0)
	_bell = AudioStreamPlayer3D.new()
	_bell.stream = sys.stream("feel/bell")
	_bell.bus = "Ambience"
	_bell.volume_db = FeelBalance.BELL_DB - 2.0
	_bell.unit_size = 90.0
	_bell.max_distance = 900.0
	_bell.max_polyphony = 4
	add_child(_bell)
	_bell.position = FeelBalance.CHURCH


## Autos und Leute [Faktor, Anteil] an diesem Tag zu dieser Stunde, mit weichem Übergang zwischen den Abschnitten.
static func level(weekday: int, hour: float) -> Vector2:
	var rows: Array = B.DAYS[B.WEEK[posmod(weekday, 7)]]
	var out := Vector2(rows[0][1], rows[0][2])
	var before: Array = B.DAYS[B.WEEK[posmod(weekday - 1, 7)]]
	var last := Vector2(before[before.size() - 1][1], before[before.size() - 1][2])
	for row: Array in rows:
		var k := clampf((hour - float(row[0])) / B.DAY_BLEND, 0.0, 1.0)
		out = last.lerp(Vector2(row[1], row[2]), k)
		last = out
	return out


## Welches Fest ist heute um diese Zeit? "" für keins.
static func festival(day: int, weekday: int, hour: float) -> String:
	for k: String in B.FESTIVALS:
		var f: Dictionary = B.FESTIVALS[k]
		if not f["on"]:
			continue
		var hours: Vector2 = f["hours"]
		var on_day := posmod(weekday, 7) == int(f["day"]) and hour >= hours.x and hour < hours.y
		if on_day and posmod(floori(float(day) / 7.0), int(f["every"])) == 0:
			return k
	return ""


func tick(delta: float) -> void:
	_ring(delta)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.6
	var l := level(GameState.weekday, GameState.hour)
	fest = forced if forced != "" else festival(GameState.day, GameState.weekday, GameState.hour)
	if fest != "":
		l = Vector2(maxf(l.x, 1.05), 1.0)
	cars = l.x
	crowd = l.y
	var traffic := sys.other("traffic") as TrafficSystem
	if traffic != null and traffic.sim != null:
		traffic.sim.day_factor = cars
	var peds: Variant = sys.game.get("peds")
	if peds is PedManager:
		(peds as PedManager).crowd = crowd
	_dress(traffic)
	_match()


# ------------------------------------------------------------------------------------------------------ Sonntagsgeläut

func _ring(delta: float) -> void:
	if posmod(GameState.weekday, 7) == 6 and GameState.hour >= RING_AT and GameState.hour < RING_AT + 0.15 and _peal_day != GameState.day:
		_peal_day = GameState.day
		peal()
	if _peal <= 0.0:
		return
	_peal -= delta
	_peal_next -= delta
	if _peal_next <= 0.0:
		_peal_next = 0.62 + 0.13 * sin(_peal * 1.9)
		var f := sys.other("feel")
		if sys.player_pos().y > -3.0 and (f == null or not bool(f.call("indoors"))):
			_bell.pitch_scale = [1.0, 1.189, 1.335, 0.891][int(_peal * 3.7) % 4]        # vier Glocken durcheinander
			_bell.play()


func peal() -> void:
	_peal = RING_TIME
	_peal_next = 0.0
	stats["peals"] += 1


# ------------------------------------------------------------------------------------------------------ Schals und Fähnchen

func _dress(traffic: TrafficSystem) -> void:
	for p: Variant in _scarves.keys():
		if not is_instance_valid(p) or not is_instance_valid(_scarves[p]) or fest == "" or (p as Node3D).global_position.distance_to(sys.player_pos()) > NEAR + 15.0:
			if is_instance_valid(_scarves[p]):
				(_scarves[p] as Node).queue_free()
			_scarves.erase(p)
	for v: Variant in _flags.keys():
		if not is_instance_valid(_flags[v]) or (_flags[v] as Node).is_queued_for_deletion() or fest == "" or (_flags[v] as Node).get_parent() != v.node:
			if is_instance_valid(_flags[v]):
				(_flags[v] as Node).queue_free()
			_flags.erase(v)
	stats["scarves"] = _scarves.size()
	stats["flags"] = _flags.size()
	if fest == "":
		return
	var f: Dictionary = B.FESTIVALS[fest]
	for m: ShaderMaterial in [_scarf_mat, _flag_mat]:
		m.set_shader_parameter("farbe1", f["colors"][0])
		m.set_shader_parameter("farbe2", f["colors"][1])
	var me := sys.player_pos()
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if _scarves.size() >= B.SCARVES_MAX:
			break
		if ped == null or ped.dead or ped.skeleton == null or _scarves.has(ped) or ped.is_in_group("cops") or ped.has_meta("betrieb") or ped.global_position.distance_to(me) > NEAR:
			continue
		if float(posmod(hash([ped.name, "schal"]), 100)) >= float(f["scarf"]) * 100.0:
			continue
		var at := BoneAttachment3D.new()
		at.bone_name = "DEF-spine.003"
		ped.skeleton.add_child(at)
		var mi := MeshInstance3D.new()
		mi.mesh = _scarf()
		mi.material_override = _scarf_mat
		mi.visibility_range_end = 60.0
		at.add_child(mi)
		mi.transform = _neck(ped.skeleton)
		_scarves[ped] = at
		break                                        # einer je Durchgang
	if traffic == null or traffic.sim == null or _flags.size() >= B.FLAGS_MAX:
		return
	for v: TrafficVeh in traffic.sim.vehicles:
		if v.node == null or not is_instance_valid(v.node) or v.kind != "car" or v.service != "" or v.vacant or v.is_emergency() or _flags.has(v) or v.node.global_position.distance_to(me) > 90.0:
			continue
		if float(posmod(hash([v.seed_value, "fahne"]), 100)) < float(f["flags"]) * 100.0:
			_flags[v] = _flag(v)
			break


## Lage des Schals im Raum des Halsknochens: aus der Ruhehaltung, damit er bei jeder Größe um den Hals liegt.
func _neck(sk: Skeleton3D) -> Transform3D:
	var i := sk.find_bone("DEF-spine.003")
	var j := sk.find_bone("DEF-head")
	if i < 0 or j < 0:
		return Transform3D.IDENTITY
	var rest := sk.get_bone_global_rest(i)
	var head := sk.get_bone_global_rest(j).origin
	return rest.affine_inverse() * Transform3D(Basis.IDENTITY, head + Vector3(0, -0.045, 0.0))


## Schal: ein weicher Ring um den Hals und zwei Enden auf der Brust (Figuren schauen nach +Z).
func _scarf() -> Mesh:
	if _scarf_mesh != null:
		return _scarf_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path: Array = []                             # Mittellinie [Ort, Breite, Dicke, Länge]
	var run := 0.0
	var prev := Vector3.INF
	var line: Array[Vector3] = [Vector3(0.05, -0.33, 0.155), Vector3(0.055, -0.22, 0.158), Vector3(0.06, -0.11, 0.135)]
	for i in 15:
		var a := -0.9 + (TAU + 1.0) * float(i) / 14.0
		line.append(Vector3(sin(a + 1.2) * 0.092, -0.02 - 0.012 * cos(a * 2.0) - 0.018 * float(i) / 14.0, cos(a + 1.2) * 0.1 + 0.012))
	line.append_array([Vector3(-0.045, -0.12, 0.14), Vector3(-0.055, -0.24, 0.165), Vector3(-0.06, -0.37, 0.16)] as Array[Vector3])
	for i in line.size():
		run += line[i].distance_to(prev) if prev != Vector3.INF else 0.0
		prev = line[i]
		path.append([line[i], run])
	var seg := 8
	var ring := func(k: int) -> Array:
		var p: Vector3 = path[k][0]
		var fwd := (path[mini(k + 1, path.size() - 1)][0] - path[maxi(k - 1, 0)][0] as Vector3).normalized()
		var out := Vector3(p.x, 0.0, p.z - 0.01).normalized()
		var side := fwd.cross(out).normalized()
		out = side.cross(fwd).normalized()
		var pts: Array = []
		for j in seg + 1:
			var a := TAU * float(j) / float(seg)
			var n := side * cos(a) + out * sin(a)
			pts.append([p + side * cos(a) * 0.046 + out * sin(a) * 0.017, n, Vector2(float(path[k][1]), float(j) / seg)])
		return pts
	for k in path.size() - 1:
		var a: Array = ring.call(k)
		var b: Array = ring.call(k + 1)
		for j in seg:
			for v: Array in [a[j], b[j], b[j + 1], a[j], b[j + 1], a[j + 1]]:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])
	_scarf_mesh = st.commit()
	return _scarf_mesh


## Fähnchen am Seitenfenster.
func _flag(v: TrafficVeh) -> Node3D:
	var root := Node3D.new()
	var box: AABB = CarModels.merged(v.model).get_aabb()
	root.position = Vector3(-v.hw * 0.86, box.end.y * 0.93, 0.35)
	var stick := CylinderMesh.new()
	stick.top_radius = 0.006
	stick.bottom_radius = 0.008
	stick.height = 0.46
	var a := MeshInstance3D.new()
	a.mesh = stick
	a.position = Vector3(0, 0.12, 0)
	root.add_child(a)
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(0.4, 0.26)
	cloth.subdivide_width = 10
	cloth.orientation = PlaneMesh.FACE_X
	var c := MeshInstance3D.new()
	c.mesh = cloth
	c.material_override = _flag_mat
	c.position = Vector3(0, 0.21, 0.2)
	root.add_child(c)
	for m: MeshInstance3D in [a, c]:
		m.visibility_range_end = 70.0
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.node.add_child(root)
	return root


# ------------------------------------------------------------------------------------------------------ Das Spiel

func _match() -> void:
	if fest == "" or not B.FESTIVALS[fest].has("game"):
		return
	var game: Vector2 = B.FESTIVALS[fest]["game"]
	if _goals_day != GameState.day:
		_goals_day = GameState.day
		_goals.clear()
		_said = false
		score = [0, 0]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([GameState.day, "spiel"])
		for i in rng.randi_range(1, 5):
			_goals.append([rng.randf_range(game.x + 0.05, game.y), 0 if rng.randf() < 0.6 else 1])
		_goals.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		while not _goals.is_empty() and float(_goals[0][0]) < GameState.hour - 0.1:       # was vorbei ist, zählt still
			score[int(_goals.pop_front()[1])] += 1
	while not _goals.is_empty() and GameState.hour >= float(_goals[0][0]):
		goal(int(_goals.pop_front()[1]))
	if GameState.hour > game.y and GameState.hour < game.y + 1.6 and score[0] > score[1] and randf() < 0.2:
		_honk()


## Ein Tor: Jubel (oder Stöhnen, tiefer und kurz) aus den Kneipen in der Nähe, Leute mit Schal reißen die Arme hoch.
func goal(who: int) -> void:
	score[who] += 1
	stats["goals"] += 1
	var snd: Variant = sys.parts.get("sound")
	var me := sys.player_pos()
	var at := me + Vector3(18, 3, 12)
	if snd != null:
		for q: Vector3 in snd.get("_pubs"):
			if q.distance_to(me) < at.distance_to(me) + 40.0:
				at = q
				break
	sys.play("jubel", at, -2.0 if who == 0 else -12.0, 120.0, 1.0 if who == 0 else 0.62)
	Events.send("match_goal", {"ours": who == 0, "score": score.duplicate()})
	for p: Variant in _scarves:
		if is_instance_valid(p) and randf() < 0.5:
			sys.say("Fan", ["Jaaa! Tor!", "Drin das Ding!", "Südtor! Südtor!"][randi() % 3] if who == 0 else ["Och nee …", "Das darf doch nicht wahr sein."][randi() % 2], p)
			break


func _honk() -> void:
	for v: TrafficVeh in _flags:
		if v.node != null and is_instance_valid(v.node) and v.node.global_position.distance_to(sys.player_pos()) < 80.0:
			stats["honks"] += 1
			for i in 3:
				get_tree().create_timer(i * 0.28).timeout.connect(_beep.bind(v.node.global_position))
			return


func _beep(at: Vector3) -> void:
	sys.play("feel/horn_taxi", at, -9.0, 80.0, 1.1)


# ------------------------------------------------------------------------------------------------------ Spielstand und Testmenü

func clear() -> void:
	forced = ""
	fest = ""
	_goals_day = -1
	_peal = 0.0
	_t = 0.0


func load_state(_d: Dictionary) -> void:
	clear()


func cheats(add: Callable, _place: Callable) -> void:
	add.call("Stadtbetrieb", "Spieltag an/aus", func() -> String:
		forced = "" if forced != "" else "spieltag"
		_goals_day = -1
		return "Spieltag: Schals und Fähnchen in Petrol und Gold" if forced != "" else "Spieltag vorbei")
	add.call("Stadtbetrieb", "Tor für den SV Südtor", func() -> String:
		goal(0)
		return "%d : %d" % score)
	add.call("Stadtbetrieb", "Sonntagsgeläut", func() -> String:
		peal()
		return "Vier Glocken, eine gute halbe Minute")
