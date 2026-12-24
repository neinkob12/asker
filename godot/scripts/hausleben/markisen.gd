extends Node3D
## Markisen (Auftrag 69, docs/hausleben.md): Jede der Stadt fährt nach Uhr, Sonne, Regen und Sturm aus und ein. In der Nähe volle Modelle
## (`Markise.build`, ein Zeichenaufruf je Stück), sonst alle zusammen ein MultiMesh. Die fest eingebauten in den Ladenfronten blendet
## `ShopFronts.drop_awnings` aus (der einzige Haken dort).
## Hören kann man auf: `markise_moved {key, shop, pos, out}` (Bewegung fertig), `rain_roofs {roofs}` (Dächer in der Nähe). Gehorcht wird
## auf `markise_hit {pos, power, dir}` (etwas stößt dagegen) und `weapon_fired` (Löcher im Tuch).

const B := preload("res://scripts/hausleben/hausleben_balance.gd")
const DATA := "res://data/hausleben_markisen.bin"
const FAR := preload("res://shaders/hausleben_markise_fern.gdshader")
const NEAR := preload("res://shaders/hausleben_markise.gdshader")

var list: Array[Markise] = []
var by_key := {}
var stats := {"near": 0, "moving": 0, "moves": 0, "drops": 0}
var _sys: HauslebenSystem
var _fronts: ShopFronts
var _letters: PackedByteArray
var _mm: MultiMesh
var _t := 0.0
var _at := 0
var _loading: Array[Markise] = []
var _order: Array = []
var _close: Array[Markise] = []          # volle Modelle
var _busy: Array[Markise] = []           # fährt, schwingt oder trägt Wasser
var _roofs: Array = []
var _cranks := {}                        # Markise -> Kurbel (Körper mit Stange)
var _by_player: Markise = null
var _drops: MultiMeshInstance3D
var _drop_mat: ShaderMaterial
var _drop_t := 0.0
var _platz := {}                         # Netz der neuen Fronten am Platz (Auftrag 68) -> Ecken der festen Markisen, leer = erledigt
var _platz_t := 0.0
var _decide_t := 0.0
var _slow_t := 0.0
var _hired := false
var _fast := false                       # in der Nähe bewegt sich eine: jedes Bild
var _dry := {}                           # Markise -> trockener Streifen auf nassem Boden (Decal)


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	_fronts = get_tree().get_first_node_in_group(ShopFronts.GROUP) as ShopFronts
	if _fronts == null or not _read():
		set_process(false)
		return
	_far_nodes()
	_drop_nodes()
	Kurbel._mesh()                            # vorwärmen, sonst kostet das erste volle Modell 4 ms
	_material(list[0])
	Events.on("weapon_fired", _on_shot)
	Events.on("markise_hit", _on_hit)
	Events.on("anprall", _on_crash)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_shot)
	Events.off("markise_hit", _on_hit)
	Events.off("anprall", _on_crash)
	for m in list:
		if m.task >= 0:
			PoolWait.done(m.task)
			m.task = -1


func _read() -> bool:
	var raw := FileAccess.get_file_as_bytes(DATA)
	if raw.size() < 8:
		return false
	var n := raw.decode_u32(0)
	var head: Dictionary = JSON.parse_string(raw.slice(4, 4 + n).get_string_from_utf8())
	if int(head["summe"]) != _fronts.size_of_file():
		push_warning("Markisen: hausleben_markisen.bin gehört zu anderen Ladenfronten, tools/build_markisen.py laufen lassen")
		return false
	_letters = raw.slice(4 + n)
	_platz = head.get("platz", {})
	var defs := {}
	for s in ShopKinds.shops():
		defs[String(s["id"])] = ShopKinds.def_of(s)
	var near := {}
	var far := {}
	for d: Dictionary in head["markisen"]:
		var m := Markise.new()
		m.key = d["key"]
		m.shop = d["shop"]
		m.kind = d["kind"]
		m.kind_def = defs.get(m.shop, {})
		m.xf = Transform3D(Basis(Vector3.UP, float(d["yaw"])), Vector3(float(d["x"]), 0.0, float(d["z"])))
		m.a = float(d["a"])
		m.b = float(d["b"])
		m.corner = d["corner"]
		for c: String in d["farben"]:
			m.colors.append(Color(c))
		m.stripes = int(d["streifen"])
		m.light_text = bool(d["hell"])
		m.cell = int(d["zelle"])
		m.near_runs = d["nah"]
		m.far_runs = d["fern"]
		m.text_from = int(d["schrift"][0])
		m.text_count = int(d["schrift"][1])
		m.index = list.size()
		m.crank = m.kind in B.AWN_CRANK_KINDS and HauslebenSystem.luck(m.key, 3) < B.AWN_CRANK_SHARE
		m.scallop = m.colors.size() > 1 or HauslebenSystem.luck(m.key, 5) < 0.35
		list.append(m)
		by_key[m.key] = m
		for e: Array in [[near, m.near_runs], [far, m.far_runs]]:
			if not (e[0] as Dictionary).has(m.cell):
				e[0][m.cell] = []
			(e[0][m.cell] as Array).append_array(e[1])
	_fronts.drop_awnings(near, far)
	return true


## Die neuen Fronten am Platz kommen verzögert aus dem Hintergrund und bringen eigene feste Markisen mit: Sobald sie stehen, fallen deren Ecken
## auf einen Punkt zusammen. An den Dateien des Platzes ändert das nichts.
func _tick_platz(delta: float) -> void:
	_platz_t -= delta
	if _platz_t > 0.0 or not PlatzLook.on():
		return
	_platz_t = 1.0
	var p: Node = _sys.game.systems.get("platz")
	if p == null:
		return
	for f: Node in p.find_children("*", "PlatzFronten", true, false):
		if not bool(f.get("ready_to_show")):
			continue
		for net: String in _platz:
			var mi := f.get_node_or_null(net) as MeshInstance3D
			if mi != null:
				for r: Array in _platz[net]:
					var none := PackedByteArray()
					none.resize(int(r[1]) * 12)
					RenderingServer.mesh_surface_update_vertex_region(mi.mesh.get_rid(), 0, int(r[0]) * 12, none)
		_platz = {}
		return


func _far_nodes() -> void:
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = Markise.far_mesh()
	_mm.instance_count = list.size()
	for m in list:
		_mm.set_instance_color(m.index, m.colors[0].srgb_to_linear())
		_set_far(m)
	var inst := MultiMeshInstance3D.new()
	inst.name = "Fern"
	inst.multimesh = _mm
	var mat := ShaderMaterial.new()
	mat.shader = FAR
	inst.material_override = mat
	add_child(inst)


func _set_far(m: Markise) -> void:
	var w := m.b - m.a if m.node == null else 0.0001
	_mm.set_instance_transform(m.index, m.xf * Transform3D(Basis.from_scale(Vector3(w, 1.0 if m.node == null else 0.0001, 1.0)), Vector3((m.a + m.b) * 0.5, 0, 0)))
	var c := m.colors[1] if m.colors.size() > 1 else m.colors[0]
	var code := float(int("l" in m.corner) + 2 * int("r" in m.corner))
	_mm.set_instance_custom_data(m.index, Color(m.out, float(m.stripes), float((c.r8 << 16) | (c.g8 << 8) | c.b8), code))


# --- Ablauf ---------------------------------------------------------------------------------------------------------------------------------

func pace() -> int:
	return 1 if _fast or _by_player != null else 7


func tick(delta: float) -> void:
	if list.is_empty():
		return
	if _sys.jumped:
		settle()
	if not _platz.is_empty():
		_tick_platz(delta)
	_decide_t += delta
	if _decide_t > 0.12:
		_decide(_decide_t)
		_decide_t = 0.0
	_tick_loading()
	_tick_player()
	_fast = false
	_slow_t += delta
	var slow := _slow_t > 0.1
	for i in range(_busy.size() - 1, -1, -1):
		var m := _busy[i]
		var near := m.dist < B.AWN_NEAR and (m.goal != m.out or m.swing != 0.0 or m.swing_v != 0.0)      # fern und beim bloßen Volllaufen reichen zehn Bilder je Sekunde
		_fast = _fast or near
		if not near and not slow:
			continue
		if not _move(m, delta if near and not bool(m.slow) else minf(_slow_t, 0.15)):
			_busy.remove_at(i)
		m.slow = not near
	if slow:
		_slow_t = 0.0
	stats["moving"] = _busy.size()
	_tick_drops(delta)


## Alles sofort so, wie Uhr und Wetter es wollen.
func settle() -> void:
	for m in list:
		m.goal = wanted(m)
		m.hold = 0.0
		_snap(m)


func _snap(m: Markise) -> void:
	m.out = m.goal
	m.speed = 0.0
	m.swing = 0.0
	m.swing_v = 0.0
	m.water = 0.0
	m.manned = false
	_silence(m)
	_show(m)
	_set_far(m)


func clear() -> void:
	_by_player = null
	for m in list:
		m.force = -1.0
		m.holes.clear()
		_set_holes(m)


## Wohin will sie? 1 draußen, 0 eingerollt.
func wanted(m: Markise) -> float:
	if m.force >= 0.0:
		if _sys.clock() < m.force_until and not _sys.storm:
			return m.force
		m.force = -1.0
	var own := HauslebenSystem.luck(m.key)
	if _sys.storm or _sys.wind > B.AWN_KEEP_WIND + 0.15:
		return 0.0
	if not _sys.open_at(m.kind_def, -B.AWN_LATE * own) or not _sys.open_at(m.kind_def, B.AWN_EARLY * (1.0 + 2.0 * own)):
		return 0.0
	if _sys.rain > B.AWN_RAIN_OUT:
		return 1.0 if m.kind in B.AWN_RAIN_KEEP and _sys.wind < B.AWN_KEEP_WIND else 0.0
	var h := _sys.hour()
	if h < B.AWN_SUN.x + own * 0.5 or h > B.AWN_SUN.y + own * 0.5:
		return 1.0 if m.kind in B.AWN_EVENING and h > 12.0 else 0.0
	if _sys.cloud > B.AWN_CLOUDY and not m.kind in B.AWN_EVENING:
		return float(HauslebenSystem.luck(m.key, 9) < 0.5)
	return 1.0


## Reihum ein paar Markisen je Bild, am Ende der Runde die Auswahl der vollen Modelle.
func _decide(delta: float) -> void:
	_t += delta
	var at := _sys.eye()
	for i in B.AWN_PER_FRAME:
		if _at >= list.size():
			_at = 0
			_pick_near()
			_t = 0.0
			return
		_check(list[_at], at)
		_at += 1
		if _hired:                             # höchstens einer kommt je Aufruf zum Kurbeln heraus, sonst dauert ein Bild lang
			_hired = false
			return


func _check(m: Markise, at: Vector3) -> void:
	m.dist = Vector2(m.xf.origin.x - at.x, m.xf.origin.z - at.z).length() - (m.b - m.a) * 0.4
	m.hold = maxf(m.hold - maxf(_t, B.AWN_TICK), 0.0)
	if m.hold <= 0.0 and m != _by_player:
		var w := wanted(m)
		if w != m.goal:
			send(m, w)
	if m.dist < (B.AWN_FREE if m.node != null or m.task >= 0 else B.AWN_NEAR):
		_order.append(m)
	elif m.node != null:
		_free(m)


func _pick_near() -> void:
	var order := _order
	_order = []
	order.sort_custom(func(p: Markise, q: Markise) -> bool: return p.dist < q.dist)
	for i in order.size():
		var m: Markise = order[i]
		if i >= B.AWN_NEAR_MAX + (2 if m.node != null else 0):
			if m.node != null:
				_free(m)
		elif m.node == null and m.task < 0:
			m.task = PoolWait.add(m.build.bind(_letters.slice(m.text_from * 8, (m.text_from + m.text_count) * 8).to_float32_array()), "Markise")
			_loading.append(m)
			break
	for m in _close:
		if _cranks.has(m):
			(_cranks[m] as Kurbel).put_away(not _sys.open_at(m.kind_def) and m.out == m.goal and _by_player != m)
		if not m.holes.is_empty() and _sys.clock() - float(m.holes[0][3]) > B.AWN_PATCH_HOURS:
			m.holes.pop_front()
			_set_holes(m)
	_tell_roofs()
	_tick_dry()


## Schickt eine Markise los. Fern steht sie gleich richtig; nah kurbelt jemand (`helfer`), wenn einer Zeit hat, sonst fährt sie von selbst.
func send(m: Markise, to: float) -> void:
	m.goal = to
	m.hold = B.AWN_HOLD
	if m.dist > B.AWN_SEEN:
		_snap(m)
		return
	m.manned = false
	if m.crank and m.node != null:
		var helfer := _sys.part("helfer")
		if helfer != null:
			m.manned = bool(helfer.call("ask", "crank", m.shop, {"markise": m}))
			_hired = m.manned
	_wake(m)


func _wake(m: Markise) -> void:
	if not _busy.has(m):
		_busy.append(m)


## Ein Bild Bewegung; false, wenn alles ruht.
func _move(m: Markise, delta: float) -> bool:
	var to := signf(m.goal - m.out)
	var full := 1.0 / (B.AWN_CRANK if m.crank else B.AWN_MOTOR)
	var want := 0.0
	if to != 0.0 and (not m.manned or m.cranked > 0.0):
		want = to * full
		if m.crank:
			m.cranked = maxf(m.cranked - delta, 0.0)
			want *= 1.05 + 0.45 * sin(m.out / full * TAU * 0.9)          # jede Umdrehung zieht an und lässt nach
	var before := m.speed
	m.speed = move_toward(m.speed, want, full * delta * 5.0)
	var was := m.out
	m.out = clampf(m.out + m.speed * delta, 0.0, 1.0)
	if to != 0.0 and signf(m.goal - m.out) != to:
		m.out = m.goal
		m.speed = 0.0
		m.manned = false
		m.swing_v += 1.6 * to
		stats["moves"] += 1
		_sound_at(m, "markise_halt", -4.0)
		_silence(m)
		_set_far(m)
		Events.send("markise_moved", {"key": m.key, "shop": m.shop, "pos": m.rail_point(0.5), "out": m.out})
	elif before == 0.0 and m.speed != 0.0:
		m.swing_v -= 0.9 * to
		_loop(m)
	# Ruck: eine Feder, die in gut einer Sekunde ausklingt
	m.swing_v += (-90.0 * m.swing - 5.0 * m.swing_v) * delta
	m.swing += m.swing_v * delta
	_tick_water(m, was, delta)
	if m.speed == 0.0 and m.sound != null and m.sound.playing and m.goal != m.out:
		m.sound.stream_paused = true
	elif m.sound != null:
		m.sound.stream_paused = false
	var still := m.out == m.goal and absf(m.swing) < 0.002 and absf(m.swing_v) < 0.02
	if still:
		m.swing = 0.0
		m.swing_v = 0.0
	_show(m)
	if m.node == null and m.dist > B.AWN_NEAR:
		_set_far(m)
	return not still or (m.water > 0.0 and m.node != null) or (_sys.rain > 0.05 and m.out > 0.3 and m.node != null)


## Regen sammelt sich in der Mulde des Tuchs; beim Einfahren läuft er vorn herunter.
func _tick_water(m: Markise, was: float, delta: float) -> void:
	if _sys.rain > 0.05 and m.out > 0.3:
		m.water = minf(m.water + _sys.rain * delta / 70.0, _sys.rain)
	elif m.water > 0.0:
		m.water = maxf(m.water - delta / 240.0, 0.0)
	if was > m.out and m.water > 0.0:
		if m.water > B.AWN_POUR and was > 0.86 and m.out <= 0.86:
			_sound_at(m, "markise_guss", 0.0)
			_splash(m)
			_soak(m)
		if m.out < 0.86:
			m.water = maxf(m.water - delta * 0.8, 0.0)


func _splash(m: Markise) -> void:
	for i in clampi(int((m.b - m.a) * 0.8), 2, 7):
		var p := m.rail_point((i + 0.5) / clampf(floorf((m.b - m.a) * 0.8), 2.0, 7.0))
		SplashFx.drops(Vector3(p.x, 0.2, p.z), 0.9)


## Wer unter der Kante steht, bekommt den Guss ab.
func _soak(m: Markise) -> void:
	var inv := m.xf.affine_inverse()
	for p: Node3D in [_sys.game.player] + get_tree().get_nodes_in_group("pedestrians"):
		var q := inv * p.global_position
		if q.x > m.a and q.x < m.b and absf(q.z - Markise.OUT) < 0.6 and absf(q.y) < 1.0:
			if p == _sys.game.player:
				Events.send("got_wet", {"pos": p.global_position, "amount": 0.5, "player": true})
				Sfx.play("deny", -12.0)
				_sys.game.hud.toast("Ein ganzer Schwall Wasser von der Markise. Danke auch.", "warn")
			else:
				Events.send("person_splashed", {"ped": p, "pos": p.global_position})


func _show(m: Markise) -> void:
	if m.node == null:
		return
	var v := Vector4(m.out, m.swing, m.water, 1.0 if m.goal > 0.5 or _sys.open_at(m.kind_def) else 0.0)
	if v.is_equal_approx(m.shown):
		return
	if absf(v.x - m.shown.x) > 0.0001:
		m.node.set_instance_shader_parameter("weg", v.x)
	if absf(v.y - m.shown.y) > 0.0005:
		m.node.set_instance_shader_parameter("schwung", v.y)
	if absf(v.z - m.shown.z) > 0.002:
		m.node.set_instance_shader_parameter("wasser", v.z)
	if v.w != m.shown.w:
		m.node.set_instance_shader_parameter("offen", v.w)
	m.shown = v
	if _cranks.has(m):
		(_cranks[m] as Kurbel).turn(m.out * B.AWN_CRANK * 0.9 * TAU)


# --- Volle Modelle -----------------------------------------------------------------------------------------------------------------------------

## Je Bild wird höchstens eines eingehängt.
func _tick_loading() -> void:
	for m in _loading:
		if not WorkerThreadPool.is_task_completed(m.task):
			continue
		_loading.erase(m)
		PoolWait.done(m.task)
		m.task = -1
		_mount(m)
		return


func _material(m: Markise) -> void:
	if m.mat != null:
		return
	m.mat = ShaderMaterial.new()
	m.mat.shader = NEAR
	for i in mini(m.colors.size(), 3):
		m.mat.set_shader_parameter(["farbe_a", "farbe_b", "farbe_c"][i], m.colors[i])
	m.mat.set_shader_parameter("farben", float(m.colors.size()))
	m.mat.set_shader_parameter("streifen", float(m.stripes))
	m.mat.set_shader_parameter("breite", Vector2(m.a, m.b))
	m.mat.set_shader_parameter("bogen", 1.0 if m.scallop else 0.0)
	m.mat.set_shader_parameter("volant_glatt", 1.0 if m.text_count > 0 else 0.0)
	m.mat.set_shader_parameter("alter", HauslebenSystem.luck(m.key, 1))
	m.mat.set_shader_parameter("samen", HauslebenSystem.luck(m.key, 2) * 30.0)


func _mount(m: Markise) -> void:
	_material(m)
	m.node = MeshInstance3D.new()
	m.node.name = "Markise_" + m.key.validate_node_name()
	m.node.mesh = m.made
	m.node.material_override = m.mat
	m.node.transform = m.xf
	m.made = null
	add_child(m.node)
	m.shown = Vector4(-9, 9, 9, 9)
	_show(m)
	_set_holes(m)
	_set_far(m)
	_close.append(m)
	stats["near"] = _close.size()
	if m.crank:
		var k := Kurbel.new()
		k.setup(self, m)
		add_child(k)
		_cranks[m] = k
	if _sys.rain > 0.05:
		_wake(m)


func _free(m: Markise) -> void:
	_close.erase(m)
	stats["near"] = _close.size()
	m.node.queue_free()
	m.node = null
	_silence(m)
	_drop_dry(m)
	if _cranks.has(m):
		(_cranks[m] as Node).queue_free()
		_cranks.erase(m)
	_set_far(m)


# --- Kurbel in der Hand des Spielers --------------------------------------------------------------------------------------------------------------

func crank_hint(m: Markise) -> String:
	if _by_player == m:
		return "E  Kurbel loslassen"
	return "E  Markise einkurbeln" if m.out > 0.5 else "E  Markise auskurbeln"


func crank_use(m: Markise) -> void:
	if _by_player == m:
		_let_go()
		return
	_by_player = m
	m.goal = 0.0 if m.out > 0.5 else 1.0
	m.manned = true
	m.force = m.goal
	m.force_until = _sys.clock() + B.AWN_FORCE_HOURS
	_wake(m)
	var helfer := _sys.part("helfer")
	if helfer != null and _sys.open_at(m.kind_def):
		helfer.call("ask", "scold", m.shop, {"text": ["He! Finger weg von meiner Kurbel!", "Lass die Markise in Ruhe, ja?", "Hast du sonst nichts zu tun?"][randi() % 3]})


func _tick_player() -> void:
	var m := _by_player
	if m == null:
		return
	if m.out == m.goal or m.node == null or not bool(_sys.game.player.active) or _sys.player_pos().distance_to(m.xf * Vector3(m.b - 0.1, 0, 0.9)) > 2.4:
		_let_go()
		return
	m.cranked = 0.2


func _let_go() -> void:
	var m := _by_player
	_by_player = null
	if m != null and m.out != m.goal:
		m.goal = m.out                       # bleibt halb draußen stehen, bis jemand weiterdreht
		m.force = m.out
		m.speed = 0.0


# --- Treffer --------------------------------------------------------------------------------------------------------------------------------------

func _on_shot(d: Dictionary) -> void:
	var from: Vector3 = d["pos"]
	var dir: Vector3 = d.get("dir", Vector3.ZERO)
	if dir.length() < 0.5:
		return
	for m in _close:
		var hit := m.cloth_hit(from, dir)
		if hit == Vector2.INF:
			continue
		m.holes.append([hit.x, hit.y, 0.022 if d.get("weapon", "") != "shotgun" else 0.05, _sys.clock()])
		while m.holes.size() > B.AWN_HOLES:
			m.holes.pop_front()
		_set_holes(m)
		m.swing_v += 0.35
		_wake(m)
		_sound_at(m, "tuch_riss", -6.0)
		return


func _set_holes(m: Markise) -> void:
	if m.node == null:
		return
	for i in B.AWN_HOLES:
		var h: Array = m.holes[i] if i < m.holes.size() else [0.0, 0.0, 0.0]
		m.node.set_instance_shader_parameter(["loch_a", "loch_b", "loch_c", "loch_d"][i], Vector4(h[0], h[1], h[2], 0.0))


## Etwas Großes stößt an das Gestell (Bus am Bordstein, Wurf): Es schaukelt und rasselt.
## Ein Fahrzeug ist gegen die Wand darunter gefahren (System `anprall`): Das ganze Gestell wackelt.
func _on_crash(d: Dictionary) -> void:
	_on_hit({"pos": (d["pos"] as Vector3) + Vector3(0, 1.6, 0), "power": float(d.get("speed", 4.0)) * 0.25})


func _on_hit(d: Dictionary) -> void:
	for m in _close:
		if m.out > 0.2 and m.rail_point(0.5).distance_to(d["pos"]) < (m.b - m.a) * 0.5 + 1.0:
			m.swing_v += clampf(float(d.get("power", 1.0)), 0.2, 4.0)
			_wake(m)
			_sound_at(m, "markise_halt", 0.0)


# --- Regen ----------------------------------------------------------------------------------------------------------------------------------------

## Meldet die Tücher in der Nähe als Dächer: Dort fällt kein Regen, und wer darunter steht, braucht keinen Schirm.
func _tell_roofs() -> void:
	var out: Array = []
	if _sys.rain > 0.02:
		for m in _close:
			if m.out > 0.3 and m.dist < B.AWN_ROOF_RANGE:
				var z := Markise.ROLL.z + Markise.DIR.z * m.reach()
				out.append({"xf": m.xf * Transform3D(Basis.IDENTITY, Vector3((m.a + m.b) * 0.5, 0, 0)), "half": (m.b - m.a) * 0.5, "back": 0.0, "front": z, "top": 2.5, "dist": m.dist})
	if out.is_empty() and _roofs.is_empty():
		return
	_roofs = out
	Events.send("rain_roofs", {"roofs": out})


## Auf nassem Pflaster bleibt unter dem Tuch ein heller, stumpfer Streifen. Ein Bild auf dem Boden, an seinen Shadern ändert das nichts. Er wird nass, wenn
## das Tuch im Regen eingefahren ist, und verschwindet, wenn ringsum alles trocken ist.
func _tick_dry() -> void:
	var life: Variant = _sys.game.systems.get("life") if _sys.game.get("systems") != null else null       # beim Trocknen kommt kein Ereignis
	var wet: float = life.model.wet if life != null and life.get("model") != null else _sys.wet
	for m in _close:
		var goal := 0.0
		if wet > 0.15 and m.out > 0.5 and m.dist < B.AWN_ROOF_RANGE and _sys.allowed("schilder"):
			goal = smoothstep(0.15, 0.6, wet)
		var d: Decal = _dry.get(m)
		if d == null:
			if goal <= 0.0:
				continue
			d = Decal.new()
			d.texture_albedo = _dry_tex()
			d.texture_orm = _dull_tex()
			d.modulate = Color(0.60, 0.585, 0.56)
			d.albedo_mix = 0.0
			d.upper_fade = 0.01
			d.lower_fade = 0.01
			d.normal_fade = 0.8                      # nur Boden, keine Wände und Beine
			d.distance_fade_enabled = true
			d.distance_fade_begin = 32.0
			d.distance_fade_length = 10.0
			var deep := Markise.ROLL.z + Markise.DIR.z * m.reach()
			d.size = Vector3(m.b - m.a + 0.5, 0.16, deep + 0.5)
			add_child(d)
			d.global_transform = m.xf * Transform3D(Basis.IDENTITY, Vector3((m.a + m.b) * 0.5, ShopFronts.FLOOR, deep * 0.5 - 0.1))
			_dry[m] = d
		d.albedo_mix = move_toward(d.albedo_mix, goal * 0.36, 0.10 if goal > d.albedo_mix else 0.2)
		if d.albedo_mix <= 0.0:
			_drop_dry(m)


func _drop_dry(m: Markise) -> void:
	if _dry.has(m):
		(_dry[m] as Node).queue_free()
		_dry.erase(m)


## In der Mitte deckend, zum Rand weich und etwas ausgefranst: Der Wind treibt Tropfen darunter.
static var _dry_img: ImageTexture
static func _dry_tex() -> Texture2D:
	if _dry_img == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.045
		var img := Image.create(128, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 128:
				var e := minf(minf(x, 127 - x) / 14.0, minf(y + 8.0, 63 - y) / 11.0)
				var a := smoothstep(0.15, 1.0, e + noise.get_noise_2d(x * 1.4, y * 1.4) * 0.7)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		img.generate_mipmaps()
		_dry_img = ImageTexture.create_from_image(img)
	return _dry_img


static var _dull_img: ImageTexture
static func _dull_tex() -> Texture2D:
	if _dull_img == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(1.0, 0.92, 0.0, 1.0))
		_dull_img = ImageTexture.create_from_image(img)
	return _dull_img


func _drop_nodes() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = 160
	mm.visible_instance_count = 0
	_drops = MultiMeshInstance3D.new()
	_drops.name = "Traufe"
	_drops.multimesh = mm
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.custom_aabb = AABB(Vector3(-2000, -5, -2000), Vector3(4000, 20, 4000))
	_drop_mat = ShaderMaterial.new()
	_drop_mat.shader = preload("res://shaders/hausleben_traufe.gdshader")
	_drops.material_override = _drop_mat
	add_child(_drops)


## Tropfen von der Vorderkante der nächsten Tücher, neu verteilt, sobald sich etwas ändert (höchstens fünfmal je Sekunde).
func _tick_drops(delta: float) -> void:
	_drop_t -= delta
	if _drop_t > 0.0:
		return
	_drop_t = 0.2
	var n := 0
	var mm := _drops.multimesh
	for m in _close:
		if m.water < 0.04 or m.out < 0.1 or m.dist > 30.0 or n >= mm.instance_count:
			continue
		var pouring := m.speed < 0.0 and m.water > 0.15
		var count := mini(int((m.b - m.a) * (6.0 if pouring else 1.5 + 2.5 * _sys.rain)), mm.instance_count - n)
		for i in count:
			var u := HauslebenSystem.luck(m.key, 100 + i)
			var p := m.rail_point(u, -Markise.VALANCE)
			mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, p))
			mm.set_instance_custom_data(n, Color(HauslebenSystem.luck(m.key, 300 + i), 1.0 if pouring else 0.0, p.y - 0.14, 0))
			n += 1
	mm.visible_instance_count = n
	stats["drops"] = n


# --- Klang ----------------------------------------------------------------------------------------------------------------------------------------

func _loop(m: Markise) -> void:
	if m.node == null or m.dist > 45.0:
		return
	if _busy.filter(func(o: Markise) -> bool: return o.sound != null and o.sound.playing).size() >= B.AWN_LOOPS:
		return
	if m.sound == null:
		m.sound = HausTon.loop(self, "markise_kurbel" if m.crank else "markise_motor", m.rail_point(0.5), -5.0)
	elif not m.sound.playing:
		m.sound.play()


func _silence(m: Markise) -> void:
	if m.sound != null:
		m.sound.queue_free()
		m.sound = null


func _sound_at(m: Markise, what: String, db: float) -> void:
	if m.dist < 45.0:
		HausTon.at(self, what, m.rail_point(0.5), db)


# --- Testmenü, Spielstand -------------------------------------------------------------------------------------------------------------------------------

func nearest(range_m := 45.0) -> Array[Markise]:
	var out: Array[Markise] = list.filter(func(m: Markise) -> bool: return m.xf.origin.distance_to(_sys.player_pos()) < range_m)
	out.sort_custom(func(p: Markise, q: Markise) -> bool: return p.xf.origin.distance_squared_to(_sys.player_pos()) < q.xf.origin.distance_squared_to(_sys.player_pos()))
	return out


func cheats(add: Callable, place: Callable) -> void:
	for e: Array in [["Markisen ausfahren", 1.0], ["Markisen einfahren", 0.0]]:
		add.call("Hausleben", e[0], func() -> String:
			var n := 0
			for m in nearest(60.0):
				m.force = e[1]
				m.force_until = _sys.clock() + B.AWN_FORCE_HOURS
				m.dist = m.xf.origin.distance_to(_sys.player_pos())
				if m.out != float(e[1]):
					send(m, e[1])
					n += 1
			return "%d Markisen fahren" % n if n > 0 else "Hier in der Nähe fährt keine")
	add.call("Hausleben", "Markisen wieder nach Uhr und Wetter", func() -> String:
		for m in list:
			m.force = -1.0
			m.hold = 0.0
		return "Sie richten sich wieder nach Sonne, Regen und Ladenschluss")
	var seen := 0
	for m in list:
		if m.crank and seen < 2:
			seen += 1
			place.call("Zur Markise mit Kurbel %d" % seen, m.xf * Vector3(m.b - 0.1, 0.2, 2.2))


func save() -> Dictionary:
	var out := {}
	for m in list:
		if m.force >= 0.0 or not m.holes.is_empty():
			out[m.key] = {"force": m.force, "until": m.force_until, "holes": m.holes.duplicate(true)}
	return out


func load_state(d: Dictionary) -> void:
	for key: String in d:
		var m: Markise = by_key.get(key)
		if m != null:
			m.force = float(d[key]["force"])
			m.force_until = float(d[key]["until"])
			m.holes = (d[key]["holes"] as Array).duplicate(true)
			_set_holes(m)


# --- Die Kurbelstange ------------------------------------------------------------------------------------------------------------------------------------

## Hängt am rechten Ende in der Öse, unten der Griff. Der Spieler (E) und die Leute aus dem Laden drehen daran.
class Kurbel extends StaticBody3D:
	const LONG := 1.42
	var awning: Markise
	var part: Node3D
	var _handle: Node3D

	func setup(p: Node3D, m: Markise) -> void:
		part = p
		awning = m
		name = "Kurbel"
		transform = m.xf * Transform3D(Basis.IDENTITY, Vector3(m.b - 0.10, 2.66, 0.40))
		collision_layer = 1
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.14, LONG + 0.2, 0.14)
		cs.shape = box
		cs.position = Vector3(0, -LONG * 0.5 - 0.1, 0)
		add_child(cs)
		_handle = Node3D.new()
		add_child(_handle)
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh()
		mi.visibility_range_end = 40.0
		_handle.add_child(mi)

	## Nach Ladenschluss steht die Stange drinnen.
	func put_away(on: bool) -> void:
		if visible == on:
			visible = not on
			process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT

	func turn(angle: float) -> void:
		_handle.rotation.y = angle

	## Griff in der Welt (dreht im Kreis von 11 cm).
	func grip() -> Vector3:
		return _handle.global_transform * Vector3(0.11, -LONG - 0.07, 0)

	func interact_hint(_p: Node) -> String:
		return part.crank_hint(awning)

	func interact(_p: Node) -> void:
		part.crank_use(awning)

	static var _shared: ArrayMesh

	static func _mesh() -> ArrayMesh:
		if _shared != null:
			return _shared
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steel := Color(0.70, 0.70, 0.69)
		var rubber := Color(0.10, 0.10, 0.11)
		ClerkProps._rod(st, Vector3(0, 0, 0), Vector3(0, -LONG, 0), 0.0085, steel, 10)
		ClerkProps._rod(st, Vector3(0, -LONG, 0), Vector3(0.11, -LONG - 0.012, 0), 0.0085, steel, 10)
		ClerkProps._rod(st, Vector3(0.11, -LONG + 0.004, 0), Vector3(0.11, -LONG - 0.14, 0), 0.015, rubber, 10)
		ClerkProps._rod(st, Vector3(0, -0.52, 0), Vector3(0, -0.74, 0), 0.0135, rubber, 10)
		st.generate_normals()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.metallic = 0.5
		mat.roughness = 0.4
		st.set_material(mat)
		_shared = st.commit()
		return _shared
