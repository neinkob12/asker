extends Node3D
## Teil `bewohner` von `hausleben` (Auftrag 69): Leute in Fenstern und auf Balkonen. Sie machen das Fenster auf, lehnen sich heraus, rauchen, telefonieren, trinken Kaffee,
## schlagen eine Decke aus oder gießen Blumen, und sie reagieren: auf Schüsse (weg vom Fenster), auf Hupen (es wird geschimpft, nachts kommt zuletzt ein Eimer Wasser),
## auf Klingeln, Klopfen und kaputte Scheiben. Ein kleiner Vorrat an Figuren reicht, weil nie viele zugleich zu sehen sind. Getroffen werden sie wie Fahrgäste
## (`SeatedPerson`). Was sie tun, steht in `HauslebenBalance.BEW_ACTS`, die Haltungen in `HelferHand`.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")
const Helfer := preload("res://scripts/hausleben/helfer.gd")
const BACK := -0.85                      # m hinter der Wand: hier steht man, bevor man ans Fenster tritt
const STAND := -0.04                     # … und hier am Fenster: Die gemalte Wand verdeckt alles, was hinter ihr steht

var pool: Array[Dictionary] = []         # {fig, hand, body, ap, state, busy}
var live: Array[Dictionary] = []
var stats := {"came": 0, "horn": 0, "poured": 0}
var _sys: HauslebenSystem
var _teile: Node
var _fen: Node
var _rng := RandomNumberGenerator.new()
var _next := 4.0
var _calm := 0.0
var _n := 0
var _build_t := 1.0
var _horns: Array = []
var _look_t := 0.0
var _greeted := {}


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	_rng.seed = 6977
	_teile = sys.part("teile")
	_fen = sys.part("fenster")
	Events.on("weapon_fired", _on_shot)
	Events.on("vehicle_blast", _on_blast)
	Events.on("horn", _on_horn)
	Events.on("glass_hit", _on_glass)
	Events.on("feel_used", _on_used)
	if _teile != null and _fen != null and sys.allowed("bewohner"):       # gleich beim Laden: Im Spiel dauerte jede Figur ein langes Bild
		for what: String in ["zigarette", "telefon", "tasse", "decke", "eimer", "kanne"]:
			HelferDing.mesh(what)
		for i in int(B.BEW_POOL[clampi(DetailsSystem.level(), 1, 2)]):
			_build()


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_shot)
	Events.off("vehicle_blast", _on_blast)
	Events.off("horn", _on_horn)
	Events.off("glass_hit", _on_glass)
	Events.off("feel_used", _on_used)


func clear() -> void:
	for a in live.duplicate():
		_end(a)
	for p in pool.duplicate():                           # die Figuren bleiben im Vorrat, bauen kostet ein langes Bild
		if bool(p["state"].get("dead", false)) or float(p["state"].get("health", 0.0)) < SeatedPerson.HEALTH:
			pool.erase(p)
			(p["fig"] as Node).queue_free()
	_calm = 0.0
	_next = 4.0
	_horns.clear()
	_greeted.clear()


# --- Vorrat ------------------------------------------------------------------------------------------------------------------------------------

## Eine Figur bauen; je Aufruf eine, damit kein Bild lang wird.
func _build() -> Dictionary:
	var look := PersonLook.roll(69700 + pool.size() * 37 + _rng.randi() % 30, "civil")
	var fig := PersonModel.instance(look)
	add_child(fig)
	for g in fig.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fig.visible = false
	var ap := fig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		ap.play("gait/Stand" if ap.has_animation("gait/Stand") else "Idle")
		ap.active = false
	var state := {}
	var body := SeatedPerson.attach(fig, null, state)
	var p := {"fig": fig, "hand": HelferHand.attach_figure(fig), "body": body, "ap": ap, "state": state, "busy": false, "sex": String(look.get("sex", "m"))}
	body.struck.connect(_on_struck.bind(p))
	if ap != null:                                       # Animation und Haltung laufen von Hand, in der Ferne seltener (`_advance`)
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	body.skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	fig.process_mode = Node.PROCESS_MODE_DISABLED        # im Vorrat rechnet das Skelett sonst in jedem Bild mit
	pool.append(p)
	return p


func _free_one() -> Dictionary:
	for p in pool:
		if not p["busy"]:
			return p
	return {}


# --- Auftritte ---------------------------------------------------------------------------------------------------------------------------------

## Jemand kommt ans Fenster oder auf den Balkon `o`. `info`: "delay", "say", "look" (Callable -> Vector3), "sec".
func appear(kind: String, o: int, act: String, info := {}) -> bool:
	var p := _free_one()
	if p.is_empty() or not _sys.allowed("bewohner") or not _teile.ready_ or live.any(func(b: Dictionary) -> bool: return b["o"] == o):
		return false
	var xf: Transform3D = _teile.xf(o)
	var feet := 0.0
	var a := {"kind": kind, "o": o, "act": act, "phase": "wait", "t": -float(info.get("delay", 0.0)), "p": p, "xf": xf, "info": info, "said": false, "loose": [],
			"sec": float(info.get("sec", _rng.randf_range(16.0, 30.0)))}
	if kind == "win":
		var size: Vector2 = _teile.size(o)
		if size.x < 0.75 or size.y < 1.15:
			return false
		feet = -0.94
		a["from"] = xf * Vector3(0, feet, BACK)
		a["to"] = xf * Vector3(0, feet, STAND)
		a["hold"] = {"sill": 0.94, "out": 0.21, "cut": true}
	else:
		var side: float = _rng.randf_range(-0.35, 0.35) * _teile.scale_of(o).x
		a["from"] = xf * Vector3(0, 0.02, BACK)
		a["to"] = xf * Vector3(side, 0.02, 0.66)
		a["hold"] = {"sill": 1.05 if _teile.name_of(o) == "b_beton" else 0.99, "out": 0.33}
	a["win"] = o
	p["busy"] = true
	live.append(a)
	return true


func pace() -> int:
	return 1 if not live.is_empty() else 8


func tick(delta: float) -> void:
	if _teile == null or _fen == null or not _teile.ready_:
		return
	if _sys.jumped:
		for a in live.duplicate():
			_end(a)
	_calm = maxf(_calm - delta, 0.0)
	var most := int(B.BEW_POOL[clampi(DetailsSystem.level(), 1, 2)])
	_build_t -= delta
	if pool.size() < most and _build_t <= 0.0:
		_build_t = 0.8
		_build()
		return
	var cam := _sys.eye()
	_n += 1
	for i in range(live.size() - 1, -1, -1):
		var a := live[i]
		a["wait_dt"] = float(a.get("wait_dt", 0.0)) + delta
		if a["phase"] != "do" or (_n + i) % 3 == 0:          # wer nur dasteht, wird jedes dritte Bild gefragt
			_run(a, a["wait_dt"], cam)
			a["wait_dt"] = 0.0
		if live.has(a):
			_advance(a, delta, (a["to"] as Vector3).distance_to(cam))
	_next -= delta
	if _next <= 0.0:
		_next = _rng.randf_range(B.BEW_EVERY.x, B.BEW_EVERY.y)
		if _calm <= 0.0 and live.size() < mini(most - 1, roundi(_fen.by_hour(B.BEW_BY_HOUR, _sys.hour()) * (0.4 if _sys.rain > 0.1 else 1.0))):
			_someone()
	_greet(delta)


func _someone(only := "", most := 14) -> bool:
	var spot := _spot(only, most)
	if spot.is_empty():
		return false
	var acts := _acts(spot[0], spot[1])
	if acts.is_empty():
		return false
	var act: String = acts[_rng.rand_weighted(PackedFloat32Array(acts.map(func(k: String) -> float: return B.BEW_ACTS[k]["w"])))]
	var sec: Vector2 = B.BEW_ACTS[act]["sec"]
	return appear(spot[0], spot[1], act, {"sec": _rng.randf_range(sec.x, sec.y)})


func _acts(kind: String, o: int) -> Array:
	var h := _sys.hour()
	return B.BEW_ACTS.keys().filter(func(k: String) -> bool:
		var d: Dictionary = B.BEW_ACTS[k]
		var hours: Array = d["hours"]
		if not kind in d["at"] or not (h >= float(hours[0]) and h < float(hours[1]) or h + 24.0 < float(hours[1])):
			return false
		return not d.has("near") or not (_teile.near(d["near"], _teile.pos(o), 1.6) as PackedInt32Array).is_empty())


## Eine Stelle, die der Spieler sehen kann: erst eine Zelle würfeln, dann ein Fenster darin.
func _spot(only: String, tries: int) -> Array:
	var me := _sys.player_pos()
	var c: float = _teile.CELL
	for i in tries:
		var kind := only if only != "" else ("balkon" if _rng.randf() < 0.45 and _sys.rain < 0.1 else "win")
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(B.BEW_RANGE.x, B.BEW_RANGE.y)
		var list: PackedInt32Array = _teile.cell_list(kind, Vector2i(floori((me.x + cos(ang) * r) / c), floori((me.z + sin(ang) * r) / c)))
		if list.is_empty():
			continue
		var o := list[_rng.randi() % list.size()]
		if _fits(kind, o, me):
			return [kind, o]
	return []


func _fits(kind: String, o: int, me: Vector3) -> bool:
	var at: Vector3 = _teile.pos(o)
	var to := me - at
	var d := Vector2(to.x, to.z).length()
	if at.y - me.y < (2.4 if kind == "win" else 2.0) or at.y - me.y > 17.0 or d < 3.0 or d > B.BEW_RANGE.y:
		return false
	if to.dot(_teile.outward(o)) < d * 0.25:
		return false
	return (_fen.value(o, "shut") < 0.1 and float(_fen.plan(o)[1]) < 0.1) if kind == "win" else true


func _run(a: Dictionary, delta: float, cam: Vector3) -> void:
	a["t"] = float(a["t"]) + delta
	var t: float = a["t"]
	var p: Dictionary = a["p"]
	var fig: Node3D = p["fig"]
	var hand: HelferHand = p["hand"]
	hand.dist = fig.global_position.distance_to(cam) if fig.visible else 0.0
	match String(a["phase"]):
		"wait":
			if t < 0.0:
				return
			_fen.hold(a["win"], "open", 1.0, 600.0)
			_fen.hold(a["win"], "shut", 0.0, 600.0)
			if _sys.night > 0.4:
				_fen.hold(a["win"], "light", 1.0, 600.0)
			if _fen.value(a["win"], "open") > 0.55 and _fen.value(a["win"], "shut") < 0.4:
				fig.global_transform = Transform3D((a["xf"] as Transform3D).basis, a["from"])
				fig.visible = true
				(p["ap"] as AnimationPlayer).active = true
				_play(p, "Walk" if a["kind"] == "balkon" else "gait/Stand")
				stats["came"] += 1
				_go(a, "in")
			elif t > 12.0:                                  # das Fenster geht nicht auf: dann eben nicht
				_end(a)
		"in":
			if _slide(a, a["from"], a["to"], delta, 1.0):
				_play(p, "gait/Stand")
				hand.begin(a["act"], a["hold"])
				_go(a, "do")
		"do":
			_do(a, delta)
			var far := (a["to"] as Vector3).distance_to(cam) > B.BEW_LEAVE
			var rain: bool = _sys.rain > 0.12 and a["act"] != "pour"
			if t > float(a["sec"]) or far or (rain and t > 3.0):
				hand.begin("")
				_go(a, "turn")
		"turn":                                              # Hände erst herein, dann weg
			if t > 0.35 / float(a.get("fast", 1.0)):
				_play(p, "Walk" if a["kind"] == "balkon" else "gait/Stand")
				_go(a, "out")
		"out":
			if _slide(a, a["to"], a["from"], delta, float(a.get("fast", 1.0))):
				_end(a)
		"dead":
			if (a["to"] as Vector3).distance_to(cam) > 90.0:
				_end(a)
				pool.erase(p)
				fig.queue_free()


## Nah in jedem Bild, in der Ferne in jedem zweiten bis fünften, außer Sicht nur selten. Die Figur selbst bleibt angehalten, sie bewegt sich nur hier.
func _advance(a: Dictionary, delta: float, dist: float) -> void:
	var p: Dictionary = a["p"]
	if not (p["fig"] as Node3D).visible:
		return
	a["due"] = float(a.get("due", 0.0)) + delta
	a["n"] = int(a.get("n", 0)) + 1
	var cam := get_viewport().get_camera_3d()
	var seen := cam != null and cam.is_position_in_frustum((a["to"] as Vector3) + Vector3(0, 1.2, 0))
	if int(a["n"]) < (20 if not seen else (1 if dist < 8.0 else (2 if dist < 13.0 else (3 if dist < 24.0 else 5)))):
		return
	a["n"] = 0
	(p["ap"] as AnimationPlayer).advance(a["due"])
	(p["body"].skeleton as Skeleton3D).advance(a["due"])
	a["due"] = 0.0


func _go(a: Dictionary, phase: String) -> void:
	a["phase"] = phase
	a["t"] = 0.0


func _slide(a: Dictionary, from: Vector3, to: Vector3, delta: float, fast: float) -> bool:
	var fig: Node3D = a["p"]["fig"]
	var walk: bool = a["kind"] == "balkon"
	var v := (1.15 if walk else 0.75) * fast
	fig.global_position = fig.global_position.move_toward(to, v * delta)
	var want: float = (a["xf"] as Transform3D).basis.get_euler().y
	if walk and fig.global_position.distance_to(to) > 0.25:
		var d := to - from
		want = atan2(d.x, d.z)
	fig.rotation.y = lerp_angle(fig.rotation.y, want, 1.0 - exp(-delta * 9.0))
	return fig.global_position.distance_to(to) < 0.01


func _play(p: Dictionary, anim: String) -> void:
	var ap: AnimationPlayer = p["ap"]
	if ap != null and ap.has_animation(anim) and ap.current_animation != anim:
		ap.play(anim, 0.25)


func _end(a: Dictionary) -> void:
	live.erase(a)
	for k: String in ["open", "shut", "light"]:
		_fen.let_go(a["win"], k)
	for n: Variant in a["loose"]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	var p: Dictionary = a["p"]
	(p["hand"] as HelferHand).drop()
	(p["fig"] as Node3D).visible = false
	(p["fig"] as Node3D).process_mode = Node.PROCESS_MODE_DISABLED
	(p["ap"] as AnimationPlayer).active = false
	p["busy"] = false


# --- Während sie dort stehen ---------------------------------------------------------------------------------------------------------------------

func _do(a: Dictionary, _delta: float) -> void:
	var p: Dictionary = a["p"]
	var hand: HelferHand = p["hand"]
	var info: Dictionary = a["info"]
	var t: float = a["t"]
	var me := _sys.player_pos() + Vector3(0, 1.5, 0)
	var at: Vector3 = a["to"]
	if info.get("me", false) or (float(a.get("seen_t", -1.0)) > 0.0):
		a["hold"]["look"] = me
		a["seen_t"] = float(a.get("seen_t", 0.0)) - _delta
	elif t > float(a.get("next_look", 0.0)):                 # die Straße entlang, manchmal auf den Spieler
		a["next_look"] = t + _rng.randf_range(2.5, 6.0)
		var xf: Transform3D = a["xf"]
		a["hold"]["look"] = me if _rng.randf() < 0.3 and me.distance_to(at) < 18.0 else xf * Vector3(_rng.randf_range(-14, 14), -at.y + 0.5, _rng.randf_range(4, 14))
	if info.has("say") and not a["said"] and t > 0.5:
		a["said"] = true
		_say(p, String(info["say"]), at)
	match String(a["act"]):
		"sill_smoke":
			var air: Node = _air()
			if air != null and hand.info.get("blow", false) and not a.get("blew", false):
				air.call("puff", "zug", _mouth(p), (a["xf"] as Transform3D).basis.z * 0.5 + Vector3(0, 0.12, 0), 0.8)
			a["blew"] = hand.info.get("blow", false)
			if t > float(a["sec"]) - 0.4 and not a.get("flicked", false):
				a["flicked"] = true
				_flick(a)
		"shake":
			var beat: float = hand.info.get("beat", 0.0)
			if beat < -0.9 and float(a.get("beat", 0.0)) >= -0.9:
				HausTon.at(self, "decke", at + Vector3(0, 1, 0), -3.0, 34.0)
				var air2: Node = _air()
				if air2 != null:
					air2.call("puff", "staub", at + Vector3(0, 0.8, 0) + (a["xf"] as Transform3D).basis.z * 0.8, (a["xf"] as Transform3D).basis.z * 0.4 + Vector3(0, -0.2, 0), 0.7)
			a["beat"] = beat
		"sill_water":
			_drip(a, hand, t)
		"pour":
			if float(hand.info.get("tip", 0.0)) > 1.1 and not a.get("poured", false):
				a["poured"] = true
				_gush(hand.tool.global_position, (a["xf"] as Transform3D).basis.z)


func _air() -> Node:
	var det: Variant = _sys.game.systems.get("details")
	var air: Variant = det.parts.get("air") if det != null else null
	return air if air is Node else null


func _mouth(p: Dictionary) -> Vector3:
	var sk: Skeleton3D = p["body"].skeleton
	return sk.global_transform * (sk.get_bone_global_pose(sk.find_bone("DEF-head")) * Vector3(0, 0.04, 0.13))


## Die Kippe fliegt im Bogen auf die Straße und glimmt dort noch kurz.
func _flick(a: Dictionary) -> void:
	var hand: HelferHand = a["p"]["hand"]
	hand.hold_thing.visible = false
	var mi := MeshInstance3D.new()
	mi.mesh = HelferDing.mesh("zigarette")
	mi.visibility_range_end = 45.0
	add_child(mi)
	var from: Vector3 = hand.hold_thing.global_position
	mi.global_position = from
	var floor_y := GunFx.floor_below(get_viewport().world_3d, from + (a["xf"] as Transform3D).basis.z * 1.6, 25.0)
	var v: Vector3 = (a["xf"] as Transform3D).basis.z * 1.9 + Vector3(_rng.randf_range(-0.6, 0.6), 1.2, 0)
	var high := maxf(from.y - floor_y, 0.5) if floor_y > -100.0 else from.y
	var sec := (v.y + sqrt(v.y * v.y + 2.0 * 9.81 * high)) / 9.81
	var tw := mi.create_tween()
	tw.tween_method(func(s: float) -> void:
		mi.global_position = from + v * s + Vector3(0, -4.905 * s * s + 0.004, 0)
		mi.rotation = Vector3(s * 9.0, 0.7, PI * 0.5), 0.0, sec, sec)
	tw.tween_interval(14.0)
	tw.tween_callback(mi.queue_free)


func _drip(a: Dictionary, hand: HelferHand, t: float) -> void:
	var pour: MeshInstance3D = a.get("pour")
	if pour == null:
		pour = MeshInstance3D.new()
		pour.mesh = Helfer._pour_mesh()
		pour.visibility_range_end = 40.0
		add_child(pour)
		a["pour"] = pour
		a["loose"].append(pour)
		a["loose"].append(HausTon.loop(pour, "giessen", hand.tool.global_position, -10.0, 14.0))
	pour.visible = float(hand.info.get("tip", 0.0)) > 0.35 and t < float(a["sec"]) - 0.6
	pour.global_transform = Transform3D((a["xf"] as Transform3D).basis, hand.tool.global_transform * Vector3(0, -0.03, 0.385))


## Ein Eimer Wasser fällt auf die Straße. Wer darunter steht, ist nass.
func _gush(from: Vector3, out: Vector3) -> void:
	stats["poured"] += 1
	var mi := MeshInstance3D.new()
	mi.mesh = _water_mesh()
	add_child(mi)
	var space := get_viewport().world_3d
	var land := from + out * 0.9
	var y := GunFx.floor_below(space, land, 25.0)
	if y < -100.0:
		y = 0.14
	var sec := sqrt(maxf(from.y - y, 0.4) * 2.0 / 9.81)
	mi.global_position = from
	var tw := mi.create_tween()
	tw.tween_method(func(s: float) -> void:
		mi.global_position = from + out * (0.9 * s / sec) + Vector3(0, -4.905 * s * s, 0)
		mi.scale = Vector3(1.0 + s * 0.7, 1.0 + s * 2.6, 1.0 + s * 0.7), 0.0, sec, sec)
	tw.tween_callback(func() -> void:
		mi.queue_free()
		var hit := Vector3(land.x, y, land.z)
		HausTon.at(self, "markise_guss", hit, 2.0, 40.0)
		for i in 4:
			SplashFx.drops(hit + Vector3(randf_range(-0.6, 0.6), 0.05, randf_range(-0.6, 0.6)), 1.0)
		for q: Node3D in [_sys.game.player] + get_tree().get_nodes_in_group("pedestrians"):
			if Vector2(q.global_position.x - hit.x, q.global_position.z - hit.z).length() < 1.5 and absf(q.global_position.y - y) < 2.2:
				if q == _sys.game.player:
					Events.send("got_wet", {"pos": q.global_position, "amount": 0.8, "player": true})
				elif q.get("model") != null:
					PersonModel.soak(q.get("model"), 0.8))


static var _water: ArrayMesh

static func _water_mesh() -> ArrayMesh:
	if _water != null:
		return _water
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 70:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.30
		var at := Vector3(cos(a) * r, rng.randf_range(-0.35, 0.35) * (1.0 - r), sin(a) * r)
		var s := rng.randf_range(0.012, 0.050) * (1.15 - r * 2.0)
		ClerkProps._ball(st, at, Vector3(s, s * rng.randf_range(1.4, 2.8), s), Color(0.78, 0.86, 0.92, 0.5), 7)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	mat.metallic_specular = 0.9
	st.set_material(mat)
	_water = st.commit()
	return _water


func _say(_p: Dictionary, text: String, at: Vector3) -> void:
	var feel: Variant = _sys.game.systems.get("feel")
	if feel == null or at.distance_to(_sys.player_pos()) > 32.0:
		return
	feel.call("say", "Oben am Fenster", text, null, at + Vector3(0, 1.5, 0), 0.0)


func _line(key: String) -> String:
	var list: Array = B.BEW_LINES[key]
	return list[_rng.randi() % list.size()]


# --- Reaktionen --------------------------------------------------------------------------------------------------------------------------------------

## Wer zu jemandem hochschaut, wird gegrüßt.
func _greet(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or live.is_empty():
		return
	for a in live:
		if a["phase"] != "do" or _greeted.has(a["o"]) or a["act"] in ["shake", "pour", "sill_scold"]:
			continue
		var to := (a["to"] as Vector3) + Vector3(0, 1.4, 0) - cam.global_position
		if to.length() < 16.0 and to.normalized().dot(-cam.global_basis.z) > 0.988:
			_look_t += delta
			a["seen_t"] = 3.0
			if _look_t > B.BEW_LOOK_UP:
				_look_t = 0.0
				_greeted[a["o"]] = true
				_say(a["p"], _line("greet_night" if _sys.night > 0.6 else "greet"), a["to"])
				if a["act"] == "sill":
					a["act"] = "sill_wave"
					(a["p"]["hand"] as HelferHand).begin("sill_wave", a["hold"])
					a["sec"] = float(a["t"]) + 3.0
			return
	_look_t = maxf(_look_t - delta, 0.0)


## Holt den Bewohner, der `at` am nächsten ist, ans Fenster.
func summon(at: Vector3, reach: float, act: String, info: Dictionary) -> bool:
	if not _teile.ready_ or _calm > 0.0 and not info.get("anyway", false):
		return false
	var best := -1
	var least := 1e9
	for o: int in _teile.near("win", at, reach):
		var q: Vector3 = _teile.pos(o)
		if q.y - at.y < 2.2 or (_teile.size(o) as Vector2).x < 0.75:
			continue
		var to := _sys.player_pos() - q
		if to.dot(_teile.outward(o)) < 0.2:
			continue
		var d := q.distance_squared_to(at)
		if d < least:
			least = d
			best = o
	if best < 0:
		return false
	if _free_one().is_empty() and pool.size() > 0:           # alle beschäftigt: Wer nur schaut, geht
		for a in live.duplicate():
			if a["phase"] == "do" and not a["info"].get("me", false):
				_end(a)
				break
	info["me"] = true
	return appear("win", best, act, info)


func _on_shot(d: Dictionary) -> void:
	if bool(d.get("silent", false)):
		return
	_bang(d.get("pos", Vector3.INF), B.BEW_NOISE)


func _on_blast(d: Dictionary) -> void:
	_bang(d.get("pos", Vector3.INF), B.BEW_NOISE * 1.6)


func _bang(at: Vector3, r: float) -> void:
	if at == Vector3.INF or not _teile.ready_:
		return
	var fresh := _calm <= 0.0
	_calm = maxf(_calm, _rng.randf_range(B.BEW_CALM.x, B.BEW_CALM.y))
	for a in live:
		if (a["to"] as Vector3).distance_to(at) < r and a["phase"] in ["in", "do", "wait"]:
			_flee(a)
	if fresh:
		_fen.startle(at, r * 0.8)


## Weg vom Fenster, so schnell es geht.
func _flee(a: Dictionary) -> void:
	a["fast"] = 3.2
	if a["phase"] == "wait":
		_end.call_deferred(a)
		return
	(a["p"]["hand"] as HelferHand).begin("")
	_go(a, "turn")


func _on_horn(d: Dictionary) -> void:
	var by_me := String(d.get("who", "")) == "player"
	if not by_me or not _teile.ready_:
		return
	var now := Time.get_ticks_msec() * 0.001
	_horns = _horns.filter(func(x: float) -> bool: return now - x < B.BEW_HORN["window"])
	if not _horns.is_empty() and now - float(_horns[-1]) < 0.35:
		return
	_horns.append(now)
	var night := _sys.hour() >= 22.0 or _sys.hour() < 6.5
	if _horns.size() >= int(B.BEW_HORN["pour"]) and night:
		_horns.clear()
		stats["horn"] += 1
		summon(d["pos"], 16.0, "pour", {"say": _line("pour"), "sec": 3.4})
	elif _horns.size() == int(B.BEW_HORN["night" if night else "day"]):
		stats["horn"] += 1
		summon(d["pos"], 26.0, "sill_scold", {"say": _line("horn_night" if night else "horn"), "sec": 5.0})


func _on_glass(d: Dictionary) -> void:
	_broken.call_deferred(d)                                 # erst wissen, ob es wirklich eine Scheibe war (`claimed` setzt das System details)


func _broken(d: Dictionary) -> void:
	var at: Vector3 = d.get("pos", Vector3.INF)
	if at == Vector3.INF or not bool(d.get("claimed", false)) or not _teile.ready_ or _calm > 0.0 or String(d.get("source", "")) in ["shot", "pellet"]:
		return
	summon(at, 7.0, "sill_scold", {"say": _line("glass"), "delay": 1.4, "sec": 6.0})


func _on_used(d: Dictionary) -> void:
	if String(d.get("what", "")) == "klingel" and _rng.randf() < 0.45:      # erst antwortet die Sprechanlage (feel), dann schaut manchmal noch jemand nach
		answer_door("bell", 4.0)


## Es hat geklingelt oder geklopft: Oben geht ein Fenster auf.
func answer_door(why: String, later := 0.0) -> bool:
	var night := _sys.hour() >= 22.0 or _sys.hour() < 6.5
	var key := "bell_night" if night else why
	return summon(_sys.player_pos(), 9.0, "sill_scold" if night else "sill", {"say": _line(key), "delay": later + _rng.randf_range(1.5, 3.0), "sec": 6.0})


func _on_struck(hit: Dictionary, p: Dictionary) -> void:
	for a in live:
		if a["p"] != p:
			continue
		if not hit["killed"]:
			_flee(a)
			return
		var hand: HelferHand = p["hand"]
		(p["ap"] as AnimationPlayer).active = true
		var keep: Dictionary = a["hold"]
		keep.erase("look")
		hand.begin("hang", keep)
		_go(a, "dead")
		_bang(a["to"], B.BEW_NOISE)


# --- Testmenü ----------------------------------------------------------------------------------------------------------------------------------------

func cheats(add: Callable, _place: Callable) -> void:
	for e: Array in [["Jemand lehnt sich aus dem Fenster", "win"], ["Jemand kommt auf den Balkon", "balkon"]]:
		add.call("Hausleben", e[0], func() -> String:
			_calm = 0.0
			return "Schau dich an den Häusern um, gleich geht etwas auf" if _someone(e[1], 200) else "Hier ist gerade kein passendes Fenster (oder alle sind schon draußen)")
	add.call("Hausleben", "Eimer Wasser von oben", func() -> String:
		_calm = 0.0
		return "Pass auf, was von oben kommt" if summon(_sys.player_pos(), 14.0, "pour", {"say": _line("pour"), "sec": 3.4}) else "Kein Fenster über dir")
