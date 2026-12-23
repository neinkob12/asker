extends Node3D
## Ein begehbares Fahrzeug (Auftrag 56): ein Wagen der Stadtbahn (drei Teile mit zwei Gelenken) oder ein Bus. Zeichnet Kasten, Glas,
## Türen, Faltenbalg, Räder, Anzeigen und Innenlicht und rechnet zwischen der Welt und dem **Gang** des Fahrzeugs um:
##
##   Gang-Koordinaten `lp` = (x nach rechts, y über der Modell-Unterkante, d Meter hinter der Nase)
##
## Im Gang bewegen sich Spieler (`transit_ride.gd`) und Fahrgäste (`transit_riders.gd`); an den Gelenken wird zwischen zwei Teilen
## überblendet, deshalb geht man auch in der Kurve ohne Stufe hindurch. Maße: data/transit_layout.json.
##
## Es gibt zwei Lagen: die der Physik (`set_physics`, je Schritt) und die des Bildes (`set_render`, je Bild überblendet). Wer an Bord
## ist, hängt am Bild; Abfragen in der Physik nehmen `phys`.

const Models := preload("res://scripts/life/transit/transit_models.gd")
const B := preload("res://scripts/life/transit/transit_balance.gd")

var kind := "tram"
var lay := {}
var vehicle: Object = null              # Zug der Simulation bzw. TrafficVeh
var owner_node: Node = null             # TramView bzw. TrafficBody
var index := 0                          # Wagen im Zug (0 vorn)
var line := ""
var dest := ""
var next_stop_text := ""
var speed := 0.0

var phys: Array = []                    # Lage je Teil (Physik)
var phys_prev: Array = []
var draw: Array = []                    # Lage je Teil (Bild)
var door := 0.0                         # 0 zu .. 1 offen (gemeinsam für alle Türen)
var door_side := 1                      # Seite, die öffnet (+1 rechts, −1 links)
var level := -1                         # 0 nah, 1 fern
var front_lit := true                   # erster Teil trägt Scheinwerfer
var rear_lit := true

var riders: Node3D = null              # Fahrgäste an Bord (transit_riders.gd), null ohne

var _c: Array = []                      # Mitte je Teil in d
var _nodes: Array = []                  # je Teil {root, holder, solid, glass, shut{-1,1}, far}
var _bellows: Array = []
var _folds: Array = []                  # je Gelenk der Balg von innen (null, bis man nah war)
var _leaves: Array = []                 # {node, sign}
var _leaf_root: Array = []              # je Tür {root, z}
var _leaf_side := 0
var _wheels: Array = []
var _signs: Array = []
var _inner: Array = []
var _door_shown := false
var _blink_shown := false
var _lamp_state := -1                   # zuletzt gesetzte Lampen (Stufe und Bremslicht), damit unveränderte Bilder nichts tun
var _spin := 0.0
var _light: OmniLight3D
var _driver: Node3D
var _seed := 0
var _params := {}


func build(k: String, seed_value := 0) -> void:
	kind = k
	_seed = seed_value
	lay = Models.layout(k)
	top_level = true
	add_to_group("transit_vehicles")
	for i in lay["parts"].size():
		var p: Dictionary = lay["parts"][i]
		_c.append(float(p["front"]) + float(p["len"]) * 0.5)
		var root := Node3D.new()
		root.name = "Teil%d" % i
		add_child(root)
		var flip: bool = p["flip"]
		var holder := Node3D.new()
		if flip:
			holder.rotation.y = PI
		root.add_child(holder)
		var body := Models.part(p["model"], "Body")
		var solid := _mi(holder, Models.whole(p["model"]))
		var glass := _mi(holder, body["glass"], false)
		var shut := {}
		for side in [-1, 1]:
			var m := Models.part(p["model"], "ShutL" if side * (-1 if flip else 1) < 0 else "ShutR")
			shut[side] = [_mi(holder, m["solid"], false), _mi(holder, m["glass"], false)]
		var far := _mi(holder, Models.part(p["model"], "Far")["solid"])
		far.visible = false
		_nodes.append({"root": root, "holder": holder, "solid": solid, "glass": glass, "shut": shut, "far": far, "model": String(p["model"]), "fine": null, "plain": null})
		phys.append(Transform3D.IDENTITY)
		phys_prev.append(Transform3D.IDENTITY)
		draw.append(Transform3D.IDENTITY)
	for j in lay["joints"].size():
		_bellows.append(_mi(self, Models.part("transit_bellows")["solid"]))
		_folds.append(null)
	_build_leaves()
	if k == "bus":
		for a in lay["axles"]:
			for side in [-1.0, 1.0]:
				var h := Node3D.new()
				h.position = Vector3(side * (float(lay["hw"]) - 0.17), float(lay["wheel_r"]), float(a) - _c[0])
				_nodes[0]["root"].add_child(h)
				var w := _mi(h, Models.part("transit_wheel")["solid"])
				if side < 0.0:
					w.rotation.y = PI
				_wheels.append({"holder": h, "mesh": w, "front": a == lay["axles"][0], "side": side})
	_build_signs()


func _mi(parent: Node, mesh: Mesh, shadow := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	if not shadow:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


## Vollwerbung (selten): weinrot mit gelben Streifen und einem erfundenen Spruch.
func set_wrap(text: String) -> void:
	for n in _nodes:
		_param(n["solid"], "wrap", 1.0)
		_param(n["far"], "wrap", 1.0)
	for i in [0, _nodes.size() - 1]:
		for side in [-1.0, 1.0]:
			var l := _label(_nodes[i]["holder"], Vector3(side * (float(lay["hw"]) + 0.008), 1.02, 7.48 - _half(i)), side * PI * 0.5, 0.30)
			l.modulate = Color(0.95, 0.75, 0.15)
			l.shaded = true
			l.text = text
			l.visibility_range_end = 90.0
			l.set_meta("fixed", true)
			_signs.append(l)


## Das Bild der Karosserie eines Teils (Prüfungen).
func mesh_of(i: int) -> MeshInstance3D:
	return _nodes[i]["solid"]


## Genauer Innenraum eines Teils: Kasten allein, darin die Ausstattung (transit_innen.glb). Der einfache Innenraum wirft dann nur noch
## den Schatten, damit die genaue Ausstattung keinen eigenen Durchgang je Lampe kostet.
func _set_fine(i: int, on: bool) -> void:
	var nd: Dictionary = _nodes[i]
	var is_on: bool = nd["fine"] != null and (nd["fine"] as Node3D).visible
	if on == is_on:
		return
	if nd["fine"] == null:
		nd["fine"] = _mi(nd["holder"], Models.inside(nd["model"]), false)
		nd["plain"] = _mi(nd["holder"], Models.part(nd["model"], "Mitte")["solid"])
		(nd["plain"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_param(nd["fine"], "door", 1.0 if _blink_shown else 0.0)
	(nd["fine"] as Node3D).visible = on
	(nd["plain"] as Node3D).visible = on
	(nd["solid"] as MeshInstance3D).mesh = Models.part(nd["model"], "Body")["solid"] if on else Models.whole(nd["model"])
	for j in _bellows.size():                 # am Gelenk neben einem genauen Teil auch der Balg
		var want := level == 0 and (_is_fine(j) or _is_fine(j + 1))
		if want and _folds[j] == null:
			_folds[j] = _mi(_bellows[j], Models.inside("transit_bellows"), false)
		if _folds[j] != null:
			(_folds[j] as Node3D).visible = want


func _is_fine(i: int) -> bool:
	return _nodes[i]["fine"] != null and (_nodes[i]["fine"] as Node3D).visible


## Abstand der Kamera zu Teil `i` (0 darin).
func _part_distance(i: int, p: Vector3) -> float:
	var q: Vector3 = (draw[i] as Transform3D).affine_inverse() * p
	return Vector2(maxf(0.0, absf(q.x) - float(lay["hw"])), maxf(0.0, absf(q.z) - _half(i))).length()


func _half(i: int) -> float:
	return float(lay["parts"][i]["len"]) * 0.5


## Ansprechbar mit E (Absprache `Player.find_interactable`): „Einsteigen“ vor einer offenen Tür. Das Mitfahren rechnet `TransitRide`.
func interact_hint(_player: Node) -> String:
	var r := get_tree().get_first_node_in_group("transit_ride") if is_inside_tree() else null
	return String(r.call("hint_for", self)) if r != null else ""


func interact(_player: Node) -> void:
	var r := get_tree().get_first_node_in_group("transit_ride")
	if r != null:
		r.call("board_at", self)


# ------------------------------------------------------------------------------------------------ Türen

func _build_leaves() -> void:
	var m := Models.part("transit_leaf_" + kind)
	for d in lay["doors"]:
		var pi := part_of(float(d))
		var root := Node3D.new()
		root.visible = false
		_nodes[pi]["root"].add_child(root)
		for sg in [-1.0, 1.0]:
			var l := Node3D.new()
			if sg > 0.0:
				l.scale = Vector3(1, 1, -1)       # zweites Blatt gespiegelt
			root.add_child(l)
			_mi(l, m["solid"], false)
			_mi(l, m["glass"], false)
			_leaves.append({"node": l, "sign": sg})
		_leaf_root.append({"root": root, "z": float(d) - _c[pi]})


## Türen: `open` 0..1 auf der Seite `side`; `warn` = Warnleuchten blinken.
func set_doors(open: float, side: int, warn: bool) -> void:
	door = open
	door_side = side
	var blink := warn and fmod(Time.get_ticks_msec() * 0.001, 0.6) < 0.36
	var open_now := open > 0.001 and level == 0
	if blink != _blink_shown:
		_blink_shown = blink
		for n in _nodes:
			_param(n["solid"], "door", 1.0 if blink else 0.0)
			if n["fine"] != null:
				_param(n["fine"], "door", 1.0 if blink else 0.0)
	if open_now != _door_shown or (open_now and side != _leaf_side):
		_door_shown = open_now
		_leaf_side = side
		for n in _nodes:
			for sd in [-1, 1]:
				for mi in n["shut"][sd]:
					mi.visible = level == 0 and not (open_now and sd == side)
		for r in _leaf_root:
			var nd: Node3D = r["root"]
			nd.visible = open_now
			nd.position = Vector3(side * (float(lay["hw"]) - 0.005), 0.0, float(r["z"]))
			nd.rotation.y = 0.0 if side > 0 else PI
	if open_now:
		# Schwenkschiebetür: erst ein Stück heraus, dann zur Seite
		var out := smoothstep(0.0, 0.28, open) * B.LEAF_OUT
		var slide := smoothstep(0.18, 1.0, open) * (float(lay["door_w"]) * 0.5 - 0.03)
		for l in _leaves:
			(l["node"] as Node3D).position = Vector3(out, 0.0, float(l["sign"]) * slide)


func door_count() -> int:
	return lay["doors"].size()


## Die Tür, in deren Öffnung `d` liegt (Rand `margin`), sonst −1.
func door_at(d: float, margin := 0.0) -> int:
	for i in lay["doors"].size():
		if absf(d - float(lay["doors"][i])) < float(lay["door_w"]) * 0.5 - margin:
			return i
	return -1


# ------------------------------------------------------------------------------------------------ Lage

func part_of(d: float) -> int:
	for i in range(lay["joints"].size() - 1, -1, -1):
		if d >= float(lay["joints"][i]):
			return i + 1
	return 0


func set_physics(xfs: Array, v: float) -> void:
	speed = v
	for i in xfs.size():
		phys_prev[i] = phys[i]
		phys[i] = xfs[i]


## Neu eingesetzt (Kartenrand, erster Aufbau): kein Überblenden vom alten Ort.
func snap(xfs: Array) -> void:
	for i in xfs.size():
		phys[i] = xfs[i]
		phys_prev[i] = xfs[i]
	set_render(xfs)


## Bild zwischen den letzten beiden Physikschritten (für Fahrzeuge ohne eigene Rechnung je Bild, also den Bus).
func render_between(alpha: float) -> void:
	var out := []
	for i in phys.size():
		out.append((phys_prev[i] as Transform3D).interpolate_with(phys[i], alpha))
	set_render(out)


func set_render(xfs: Array) -> void:
	for i in xfs.size():
		draw[i] = xfs[i]
		(_nodes[i]["root"] as Node3D).global_transform = xfs[i]
	for j in _bellows.size():
		var a: Transform3D = draw[j]
		var b: Transform3D = draw[j + 1]
		var pos := (a * Vector3(0, 0, _half(j)) + b * Vector3(0, 0, -_half(j + 1))) * 0.5
		var ya := a.basis.get_euler().y
		var dy := wrapf(b.basis.get_euler().y - ya, -PI, PI)
		var mi: MeshInstance3D = _bellows[j]
		mi.global_transform = Transform3D(Basis(Vector3.UP, ya + dy * 0.5), pos)
		mi.set_instance_shader_parameter("kink", dy)
		if _folds[j] != null:
			(_folds[j] as MeshInstance3D).set_instance_shader_parameter("kink", dy)


## Gang → Welt mit den Lagen `xfs` (`draw` oder `phys`).
func to_world(lp: Vector3, xfs: Array) -> Vector3:
	return frame_at(lp.z, xfs) * Vector3(lp.x, lp.y, 0.0)


## Lage des Querschnitts bei `d`: Ursprung auf der Achse, −z nach vorn. An den Gelenken überblendet.
func frame_at(d: float, xfs: Array) -> Transform3D:
	var i := part_of(d)
	var a: Transform3D = (xfs[i] as Transform3D).translated_local(Vector3(0, 0, d - float(_c[i])))
	for j in lay["joints"].size():
		var jd: float = lay["joints"][j]
		if absf(d - jd) < B.JOINT_BLEND:
			var o: int = j if i == j + 1 else j + 1
			var b: Transform3D = (xfs[o] as Transform3D).translated_local(Vector3(0, 0, d - float(_c[o])))
			return a.interpolate_with(b, 0.5 * (1.0 - absf(d - jd) / B.JOINT_BLEND))
	return a


## Welt → Gang (gut genug überall, genau abseits der Gelenke).
func to_lane(p: Vector3, xfs: Array) -> Vector3:
	var best := Vector3.ZERO
	var best_e := INF
	for i in xfs.size():
		var q: Vector3 = (xfs[i] as Transform3D).affine_inverse() * p
		var e := maxf(0.0, absf(q.z) - _half(i)) + absf(q.x) * 0.001
		if e < best_e:
			best_e = e
			best = Vector3(q.x, q.y, q.z + float(_c[i]))
	return best


func yaw_at(d: float, xfs: Array) -> float:
	return frame_at(d, xfs).basis.get_euler().y


## Entfernung von `p` zur Außenhaut (Meter, Ebene, 0 im Wagen).
func distance_to_point(p: Vector3) -> float:
	var best := INF
	for i in draw.size():
		var q: Vector3 = (draw[i] as Transform3D).affine_inverse() * p
		best = minf(best, Vector2(maxf(0.0, absf(q.x) - float(lay["hw"])), maxf(0.0, absf(q.z) - _half(i))).length())
	return best


# ------------------------------------------------------------------------------------------------ Bild je Bild

func set_level(l: int) -> void:
	if l == level:
		return
	level = l
	for n in _nodes:
		(n["solid"] as Node3D).visible = l == 0
		(n["glass"] as Node3D).visible = l == 0
		(n["far"] as Node3D).visible = l == 1
		for sd in [-1, 1]:
			for mi in n["shut"][sd]:
				mi.visible = l == 0
	for r in _leaf_root:
		(r["root"] as Node3D).visible = false
	for s in _signs:
		(s as Node3D).visible = l == 0
	for w in _wheels:
		(w["holder"] as Node3D).visible = l == 0
	_door_shown = false
	if l != 0 and _driver != null:
		_driver.queue_free()
		_driver = null
	if l != 0 and _light != null:
		_light.visible = false


## Jedes Bild vom Besitzer: Stufe nach Abstand, Lampen, Räder.
func update_visual(cam: Vector3, night: float, braking: bool, delta: float, steer := 0.0, force_far := false) -> void:
	var dist := distance_to_point(cam)
	set_level(1 if force_far or dist > B.NEAR_LOD * (1.08 if level == 0 else 1.0) else 0)
	var n := _nodes.size()
	var reach := B.INNER_RANGE if dist == 0.0 else B.INNER_RANGE_OUT
	for i in n:
		_set_fine(i, level == 0 and dist < reach * 1.12 and _part_distance(i, cam) < reach * (1.12 if _is_fine(i) else 1.0))
	var lamps := level * 8 + int(braking) + 2 * int(front_lit) + 4 * int(rear_lit)
	for i in (n if lamps != _lamp_state else 0):
		var nd: Dictionary = _nodes[i]
		var is_front := i == 0 and front_lit
		var is_rear := i == n - 1 and rear_lit
		var mi: MeshInstance3D = nd["solid"] if level == 0 else nd["far"]
		_param(mi, "head", 1.0 if is_front else 0.0)
		_param(mi, "rear", 1.0 if is_rear else 0.0)
		_param(mi, "brake", 1.0 if (is_rear and braking) else 0.0)
	_lamp_state = lamps
	if kind == "bus" and level == 0:
		_spin = fmod(_spin + speed * delta / float(lay["wheel_r"]), TAU)
		for w in _wheels:
			(w["mesh"] as Node3D).rotation.x = _spin * (1.0 if float(w["side"]) < 0.0 else -1.0)
			if w["front"]:
				(w["holder"] as Node3D).rotation.y = steer
	# Ein weiches Innenlicht für die Figuren, nur ganz nah und nur im Dunkeln
	var want := level == 0 and dist < B.LIGHT_RANGE and night > 0.15
	if want and _light == null:
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.95, 0.86)
		_light.omni_range = 9.0
		_light.omni_attenuation = 0.7
		_light.shadow_enabled = false
		_light.light_specular = 0.1
		add_child(_light)
	if _light != null:
		_light.visible = want
		if want:
			_light.light_energy = 0.9 * night
			var lp := to_lane(cam, draw)
			_light.global_position = to_world(Vector3(0.0, 2.4, clampf(lp.z, 4.0, float(lay["len"]) - 4.0)), draw)
	if level == 0 and dist < B.DRIVER_RANGE and _driver == null and front_lit:
		_add_driver()
	if riders != null:
		riders.tick(delta, dist)


## Shader-Wert je Instanz nur bei Änderung setzen.
func _param(mi: MeshInstance3D, pname: String, v: float) -> void:
	var d: Dictionary = _params.get_or_add(mi, {})
	if d.get(pname, 0.0) != v:
		d[pname] = v
		mi.set_instance_shader_parameter(pname, v)


## Eine Person am Steuer (nur vorn und nur nah).
func _add_driver() -> void:
	_driver = sitting_figure(70000 + _seed)
	_nodes[0]["root"].add_child(_driver)
	_driver.position = Vector3(float(lay["driver"][0]), float(lay["floor"]), float(lay["driver"][1]) - _c[0])
	_driver.rotation.y = PI


## Eine sitzende Figur ohne Verstand (Fahrpersonal, Fahrgäste); schaut in ihre +z-Richtung, Füße bei y = 0.
static func sitting_figure(seed_value: int) -> Node3D:
	return figure(seed_value, "Sitting_Idle")


static func figure(seed_value: int, anim: String) -> Node3D:
	var fig: Node3D = PersonModel.instance(PersonLook.roll(seed_value, "civil"))
	var ap := fig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation(anim):
		ap.play(anim)
		ap.seek(float(seed_value % 11) * 0.23, true)
	for mi in fig.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return fig


# ------------------------------------------------------------------------------------------------ Anzeigen

func _label(parent: Node3D, pos: Vector3, yaw: float, size: float, tilt := 0.0) -> Label3D:
	var l := Label3D.new()
	l.font_size = 64
	l.pixel_size = size / 64.0
	l.outline_size = 0
	l.modulate = B.SIGN_COLOR
	l.shaded = false
	l.double_sided = false
	l.position = pos
	l.rotation = Vector3(tilt, yaw, 0.0)
	l.visibility_range_end = B.SIGN_RANGE
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	parent.add_child(l)
	return l


func _build_signs() -> void:
	var n := _nodes.size()
	var hw: float = lay["hw"]
	var sd: float = lay["side_sign"][0]
	var sy: float = lay["side_sign"][1]
	var h0 := _half(0)
	if kind == "tram":
		for e in [0, n - 1]:
			var h: Node3D = _nodes[e]["holder"]
			_signs.append(_label(h, Vector3(0, 2.61, -h0 + 0.385), PI, 0.26, -0.305))
			for side in [-1.0, 1.0]:
				_signs.append(_label(h, Vector3(side * (hw + 0.012), sy, sd - h0), side * PI * 0.5, 0.15))
			var l := _label(h, Vector3(0, float(lay["floor"]) + 1.93, -h0 + 2.12 + 0.06), 0.0, 0.10)
			_inner.append(l)
			_signs.append(l)
	else:
		var r: Node3D = _nodes[0]["root"]
		_signs.append(_label(r, Vector3(0, 2.42, -h0 + 0.135), PI, 0.24, -0.12))
		_signs.append(_label(r, Vector3(hw + 0.02, sy, sd - h0), PI * 0.5, 0.16))
		var back := _label(r, Vector3(0.71, 2.02, h0 + 0.015), 0.0, 0.22)
		back.set_meta("short", true)
		_signs.append(back)
		var l := _label(r, Vector3(0, float(lay["ceil"]) - 0.14, -h0 + 2.17), 0.0, 0.09)
		_inner.append(l)
		_signs.append(l)


func set_texts(line_: String, dest_: String, next_: String) -> void:
	if line_ == line and dest_ == dest and next_ == next_stop_text:
		return
	line = line_
	dest = dest_
	next_stop_text = next_
	for s in _signs:
		var l := s as Label3D
		if l.has_meta("fixed"):
			continue
		if _inner.has(l):
			l.text = next_ if next_ != "" else "%s  %s" % [line, dest]
		elif l.has_meta("short"):
			l.text = line
		else:
			l.text = "%s %s" % [line, dest]
