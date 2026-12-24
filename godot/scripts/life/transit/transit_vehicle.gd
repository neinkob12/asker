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
var driver_state := {}                  # Fahrpersonal: {health, dead, pose, gone, lp} (Auftrag 67), überlebt die Ferne
var driver_body: SeatedPerson
signal driver_struck(info: Dictionary)
var _seed := 0
var _params := {}
var _holes: Array = []                  # Einschusslöcher in den Scheiben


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
		if nd["plain"] == null:
			nd["plain"] = _mi(nd["holder"], Models.part(nd["model"], "Mitte")["solid"])
		(nd["plain"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_param(nd["fine"], "door", 1.0 if _blink_shown else 0.0)
	(nd["fine"] as Node3D).visible = on
	(nd["plain"] as Node3D).visible = on
	if nd.has("own"):
		_show_middle(nd)
	else:
		(nd["solid"] as MeshInstance3D).mesh = Models.part(nd["model"], "Body")["solid"] if on else Models.whole(nd["model"])
	for j in _bellows.size():                 # am Gelenk neben einem genauen Teil auch der Balg
		var want := level == 0 and (_is_fine(j) or _is_fine(j + 1))
		if want and _folds[j] == null:
			_folds[j] = _mi(_bellows[j], Models.inside("transit_bellows"), false)
		if _folds[j] != null:
			(_folds[j] as Node3D).visible = want


## Eigene Karosserie samt Glas statt der gemeinsamen (Bus des Spielers, `bus_vehicle.gd`): So sieht man Beulen und zerschossene Scheiben.
## Der einfache Innenraum steht dann als eigenes Netz darin, solange der genaue fern ist.
func set_body(mesh: Mesh) -> void:
	var nd: Dictionary = _nodes[0]
	nd["own"] = true
	(nd["solid"] as MeshInstance3D).mesh = mesh
	(nd["glass"] as MeshInstance3D).mesh = null
	if nd["plain"] == null:
		nd["plain"] = _mi(nd["holder"], Models.part(nd["model"], "Mitte")["solid"])
	_show_middle(nd)


func _show_middle(nd: Dictionary) -> void:
	var fine: bool = nd["fine"] != null and (nd["fine"] as Node3D).visible
	var plain: MeshInstance3D = nd["plain"]
	plain.visible = level != 1
	plain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if fine else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Die Räder zeichnet ab jetzt der Besitzer (gefederte Räder des fahrbaren Busses).
func drop_wheels() -> void:
	for w in _wheels:
		(w["holder"] as Node).queue_free()
	_wheels.clear()


func body_seed() -> int:
	return _seed


## Nummer der Tür, die `d` am nächsten liegt.
func nearest_door(d: float) -> int:
	var best := 0
	for i in lay["doors"].size():
		if absf(float(lay["doors"][i]) - d) < absf(float(lay["doors"][best]) - d):
			best = i
	return best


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
		if n.has("own"):
			_show_middle(n)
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
		drop_driver()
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
	if level == 0 and dist < B.DRIVER_RANGE and _driver == null and front_lit and not bool(driver_state.get("gone", false)):
		_add_driver()
	if riders != null:
		riders.tick(delta, dist)


## Shader-Wert je Instanz nur bei Änderung setzen.
func _param(mi: MeshInstance3D, pname: String, v: float) -> void:
	var d: Dictionary = _params.get_or_add(mi, {})
	if d.get(pname, 0.0) != v:
		d[pname] = v
		mi.set_instance_shader_parameter(pname, v)


## Eine Person am Steuer (nur vorn und nur nah). Tot liegt sie, wo sie hingefallen ist oder hingezogen wurde (`driver_state`).
func _add_driver() -> void:
	_driver = sitting_figure(driver_seed())
	_nodes[0]["root"].add_child(_driver)
	var lp: Vector3 = driver_state.get("lp", driver_seat())
	seat_figure(_driver, lp)
	_driver.rotation.y = PI
	driver_body = SeatedPerson.attach(_driver, self, driver_state)
	driver_body.struck.connect(func(info: Dictionary) -> void: driver_struck.emit(info))


func seat_figure(fig: Node3D, lp: Vector3) -> void:
	fig.position = Vector3(lp.x, lp.y, lp.z - _c[0])


## Der Fahrer ist ausgestiegen (geflohen oder herausgeholt), der Platz bleibt leer.
func leave_driver() -> void:
	drop_driver()
	driver_state["gone"] = true


## Samen seines Aussehens: Draußen ist es derselbe Mensch.
func driver_seed() -> int:
	return 70000 + _seed + int(driver_state.get("shift", 0)) * 131


## Wo die Füße des Fahrers stehen (Gang).
func driver_seat() -> Vector3:
	return Vector3(float(lay["driver"][0]), float(lay["floor"]), float(lay["driver"][1]))


func drop_driver() -> void:
	if _driver != null and is_instance_valid(_driver):
		_driver.queue_free()
	_driver = null
	driver_body = null


## Lebt noch jemand am Steuer?
func has_driver() -> bool:
	return not bool(driver_state.get("dead", false)) and not bool(driver_state.get("gone", false))


## Eine neue Person übernimmt (Ablösung), der oder die alte ist weg.
func new_driver() -> void:
	drop_driver()
	driver_state = {"shift": int(driver_state.get("shift", 0)) + 1}


# ------------------------------------------------------------------------------------------------ Treffer im Wagen (Auftrag 67)

## Gehört dieser Körper der Physik zum Kasten dieses Wagens?
func is_shell(node: Node) -> bool:
	return node == owner_node or node != null and node.has_meta("interactable") and node.get_meta("interactable") == self


## Liegt `p` im Innenraum?
func contains(p: Vector3) -> bool:
	if draw.is_empty() or (draw[int(draw.size() / 2.0)] as Transform3D).origin.distance_squared_to(p) > 900.0:
		return false
	var q := to_lane(p, draw)
	return absf(q.x) < float(lay["hw"]) and q.y > 0.0 and q.y < float(lay["ceil"]) + 0.3 and q.z > 0.0 and q.z < float(lay["len"])


## Wo die Strecke von `from` nach `to` im Wagen auf Boden, Decke, Wand oder Stirnseite trifft: {position, normal, node, collider} oder leer.
func inside_hit(from: Vector3, to: Vector3) -> Dictionary:
	var a := to_lane(from, draw)
	var fr := frame_at(a.z, draw)
	var d := fr.basis.inverse() * (to - from)
	var best := 1.0
	var n := Vector3.ZERO
	var w: float = lay["inner"]
	for plane: Array in [[Vector3.RIGHT, w - a.x, d.x], [Vector3.LEFT, w + a.x, -d.x], [Vector3.UP, float(lay["ceil"]) - a.y, d.y],
			[Vector3.DOWN, a.y - float(lay["floor"]), -d.y], [Vector3.BACK, float(lay["len"]) - 0.1 - a.z, d.z], [Vector3.FORWARD, a.z - 0.1, -d.z]]:
		if float(plane[2]) > 0.0001 and float(plane[1]) / float(plane[2]) < best:
			best = maxf(0.0, float(plane[1]) / float(plane[2]))
			n = -(plane[0] as Vector3)
	if n == Vector3.ZERO:
		return {}
	return {"position": from + (to - from) * best, "normal": fr.basis * n, "node": _nodes[part_of(clampf(a.z + d.z * best, 0.0, float(lay["len"])))]["root"], "collider": self}


## Eine Kugel (oder ein Ding) trifft bei `pos` auf die Außenhaut: Ist dort Glas, bleibt ein Loch mit Rissen. Höchstens `HOLES_MAX` je Wagen.
func glass_hit(pos: Vector3, _dir: Vector3) -> bool:
	var q := to_lane(pos, draw)
	var band: Array = B.GLASS_BAND[kind]
	if q.y < float(band[0]) or q.y > float(band[1]):
		return false
	var end := q.z < 0.5 or q.z > float(lay["len"]) - 0.5
	if not end and absf(q.x) < float(lay["inner"]) - 0.2:
		return false
	if level != 0:
		return true
	var i := part_of(clampf(q.z, 0.0, float(lay["len"])))
	var m: MeshInstance3D
	if _holes.size() >= B.HOLES_MAX:
		m = _holes.pop_front()
		m.get_parent().remove_child(m)
	else:
		m = MeshInstance3D.new()
		m.mesh = _hole_mesh()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holes.append(m)
	_nodes[i]["root"].add_child(m)
	var side := Vector3(signf(q.x), 0, 0) if not end else Vector3(0, 0, -1.0 if q.z < 0.5 else 1.0)
	var out := Vector3(side.x * (float(lay["hw"]) + 0.006), q.y, q.z - float(_c[i])) if not end else Vector3(q.x, q.y, q.z - float(_c[i])) + side * 0.02
	var turn := fposmod(q.z * 7.3 + q.y * 5.1, TAU)
	m.transform = Transform3D(Basis.looking_at(-side, Vector3.UP) * Basis(Vector3.BACK, turn), out)
	return true


static var _hole_quad: QuadMesh


## Loch mit Rissen, von beiden Seiten zu sehen (dieselbe Zeichnung wie an Fenstern der Häuser, `assets/fx/loch.png`, Spalte Glas).
static func _hole_mesh() -> QuadMesh:
	if _hole_quad == null:
		_hole_quad = QuadMesh.new()
		_hole_quad.size = Vector2(0.42, 0.42)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = preload("res://assets/fx/loch.png")
		mat.uv1_scale = Vector3(0.25, 0.5, 1.0)
		mat.uv1_offset = Vector3(0.5, 0.0, 0.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.35
		_hole_quad.material = mat
	return _hole_quad


## Querschnitt des Wagens, in dem `who` ist: Ursprung auf der Achse, −z nach vorn (für `BodyStage`).
func frame_of(who: Node3D) -> Transform3D:
	return frame_at(to_lane(who.global_position, draw).z, draw)


## Der Wagen rund um `who` als Kästen im Raum von `frame_of`: Boden, Decke, Wände, Sitze, Trennwände.
func stage_boxes(who: Node3D) -> Array:
	var lp := to_lane(who.global_position, draw)
	var fl: float = lay["floor"]
	var top: float = lay["ceil"]
	var w: float = lay["inner"]
	var out := [AABB(Vector3(-2, fl - 0.5, -5), Vector3(4, 0.5, 10)), AABB(Vector3(-2, top, -5), Vector3(4, 0.4, 10)),
		AABB(Vector3(-w - 0.5, fl, -5), Vector3(0.5, top - fl, 10)), AABB(Vector3(w, fl, -5), Vector3(0.5, top - fl, 10))]
	for s in lay["solids"]:
		var z0 := float(s[2]) - lp.z
		var z1 := float(s[3]) - lp.z
		if z1 < -4.0 or z0 > 4.0:
			continue
		if lp.x > float(s[0]) and lp.x < float(s[1]) and z0 < 0.0 and z1 > 0.0 and _seat_in(s).is_empty():
			# Er sitzt darin: der Führerstand. Vorn das Pult, hinten die Trennwand, unter ihm der Sitz
			out.append(AABB(Vector3(-w, fl, z0 - 0.5), Vector3(2.0 * w, top - fl, 0.5 + maxf(0.0, -0.62 - z0))))
			out.append(AABB(Vector3(-w, fl, z1), Vector3(2.0 * w, top - fl, 0.1)))
			var seat := driver_seat() - Vector3(0, 0, lp.z)
			out.append(AABB(Vector3(seat.x - 0.24, fl, seat.z - 0.02), Vector3(0.48, 0.4, 0.42)))
			out.append(AABB(Vector3(seat.x - 0.22, fl, seat.z + 0.4), Vector3(0.44, 1.05, 0.08)))
			continue
		var seats := _seat_in(s)
		if seats.is_empty():
			out.append(AABB(Vector3(float(s[0]), fl, z0), Vector3(float(s[1]) - float(s[0]), top - fl, z1 - z0)))
			continue
		var pan := 0.4 + float(seats[3])
		out.append(AABB(Vector3(float(s[0]), fl, z0), Vector3(float(s[1]) - float(s[0]), pan, z1 - z0)))
		var back := z1 - 0.07 if float(seats[2]) > 0.0 else z0
		out.append(AABB(Vector3(float(s[0]), fl, back), Vector3(float(s[1]) - float(s[0]), pan + 0.62, 0.07)))
	return out


## Ein Sitz, der in diesem Hindernis steht ([x, d, Richtung, Höhe]) oder leer.
func _seat_in(s: Array) -> Array:
	for seat in lay["seats"]:
		if float(seat[0]) > float(s[0]) and float(seat[0]) < float(s[1]) and float(seat[1]) > float(s[2]) - 0.05 and float(seat[1]) < float(s[3]) + 0.05:
			return seat
	return []


## Wohin im Wagen es von `at` aus in Richtung `dir` spritzt: Boden, Wand oder beides ([{node, pos, normal}]).
func inner_surface(at: Vector3, dir: Vector3) -> Array:
	var out := []
	var lp := to_lane(at, draw)
	var fr := frame_at(lp.z, draw)
	var d := (fr.basis.inverse() * dir).normalized()
	var node: Node3D = _nodes[part_of(clampf(lp.z, 0.0, float(lay["len"])))]["root"]
	var p := Vector3(lp.x, lp.y, 0.0)
	var fl: float = lay["floor"]
	var w: float = float(lay["inner"]) - 0.015
	if absf(d.x) > 0.35:
		var t := (signf(d.x) * w - p.x) / d.x
		var q := p + d * t
		if t < 2.2 and q.y > fl + 0.1 and q.y < float(lay["ceil"]):
			out.append({"node": node, "pos": fr * q, "normal": fr.basis.x * -signf(d.x)})
	var drop := p + Vector3(d.x, 0, d.z) * (0.0 if d.y < -0.9 else 0.35)
	drop.y = fl + 0.012
	drop.x = clampf(drop.x, -w, w)
	out.append({"node": node, "pos": fr * drop, "normal": Vector3.UP})
	return out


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
