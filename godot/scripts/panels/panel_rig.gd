class_name PanelRig
extends Node3D
## Bewegliche Türen, Haube und Klappe eines Autos (Auftrag 67, docs/details-autos.md). Hängt unter der Karosserie und trägt je Teil ein Scharnier.
##   fahrbares Auto: `PanelRig.of(v)`, dann `spring(kind)` (springt auf und bleibt lose) oder `swing(kind, true)` (jemand macht sie auf und zu)
##   Verkehr:        `PanelRig.for_body(node, mi, model, paint)`; dort nur `swing`
## Gerechnet wird je Teil ein Pendel am Scharnier: Trägheit des Wagens, Schwerkraft, Fahrtwind, Anschläge mit Rückprall.

const OPEN_TIME := 0.42                  # s, wenn jemand die Tür aufmacht
const SHOW := 70.0                       # m, bis dahin sieht man die Räume dahinter

var car: Node3D                          # fahrbares Auto oder null
var view: MeshInstance3D                 # die Karosserie, unter der das Gestell hängt
var cut: PanelCut
var panels := {}                         # Teil -> {node, mi, open, vel, rest, loose, target, hold}
var paint: Material                      # nur Verkehr: Lack
var hits := 0                            # Anschläge (für Prüfungen)
var _bays := {}
var _model := ""
var _last_vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _sound_t := 0.0
var _whole: Mesh                         # Verkehr: das unzerteilte Netz
var _coat: Array = []                    # Streifen und Schrift eines Einsatzwagens, die mit der Tür gehen: {node, home, whole, at}


## Gestell eines fahrbaren Autos; `make` legt es an. null, wenn das Modell keine Fugen hat (Löschfahrzeug, Bus) oder es ausgebrannt ist.
static func of(v: Node3D, make := true) -> PanelRig:
	var body: MeshInstance3D = v.body_mi
	var rig := body.get_node_or_null("Klappen") as PanelRig
	if rig != null or not make:
		return rig
	if v.car_damage.cut == null or v.has_exploded:
		return null
	rig = PanelRig.new()
	rig.name = "Klappen"
	rig.car = v
	rig.view = body
	rig.cut = v.car_damage.cut
	rig._model = rig.cut.model
	rig._last_vel = v.linear_velocity
	body.add_child(rig)
	return rig


static func for_body(mi: MeshInstance3D, model: String, lack: Material) -> PanelRig:
	var rig := mi.get_node_or_null("Klappen") as PanelRig
	if rig != null:
		return rig
	var c := PanelCut.of(model)
	if c == null:
		return null
	rig = PanelRig.new()
	rig.name = "Klappen"
	rig.view = mi
	rig.cut = c
	rig._model = model
	rig.paint = lack
	rig._whole = mi.mesh
	mi.add_child(rig)
	return rig


func has(kind: String) -> bool:
	return cut.kinds.has(kind) and not (car != null and car.lost_parts.has(kind))


func is_open(kind: String) -> bool:
	return panels.has(kind) and float(panels[kind]["open"]) > 0.03


# ------------------------------------------------------------------------------------------------------ Aufspringen, Öffnen, Abreißen

## Das Schloss ist hin: Das Teil springt mit `vel` (rad/s) auf und klappert ab jetzt.
func spring(kind: String, vel: float) -> void:
	if not has(kind):
		return
	_ensure([kind])
	var p: Dictionary = panels[kind]
	p["loose"] = true
	p["target"] = -1.0
	p["vel"] = maxf(float(p["vel"]), vel)
	p["rest"] = {"hood": 0.14, "trunk": 0.06}.get(kind, 0.035)
	set_process(true)


## Jemand macht das Teil auf oder zu. Mit `hold` (s) geht es danach von selbst wieder zu.
func swing(kinds: Array, open: bool, hold := 0.0) -> void:
	var list: Array = kinds.filter(has)
	if open and not list.is_empty():
		# Im Verkehr trennt sich immer das ganze Türwerk (ein geteiltes Netz je Modell), bewegt wird nur, was gemeint ist
		_ensure(list if car != null else cut.kinds.keys().filter(func(k: String) -> bool: return k.begins_with("door_")))
	for kind: String in list:
		if panels.has(kind) and not bool(panels[kind]["loose"]):
			var p: Dictionary = panels[kind]
			if open and float(p["target"]) <= 0.0 and float(p["open"]) < 0.05:
				_sound("res://assets/audio/feel/car_door_open.wav", kind, -5.0)
			p["target"] = float(cut.kinds[kind]["max"]) * 0.88 if open else 0.0
			p["hold"] = hold if open else 0.0
	set_process(true)


## Das Teil ist ab (`CarFx.drop_part` hat Netz und Lage schon genommen).
func drop(kind: String) -> void:
	if panels.has(kind):
		(panels[kind]["node"] as Node).queue_free()          # mit Folie und Schrift
		panels.erase(kind)
	_show_bays()


## Lage des Teils in der Welt, für den losgerissenen Körper.
func leaf_transform(kind: String) -> Transform3D:
	return (panels[kind]["mi"] as Node3D).global_transform if panels.has(kind) else view.global_transform


func _ensure(list: Array) -> void:
	var fresh := false
	for kind: String in list:
		if panels.has(kind):
			continue
		fresh = true
		var hinge := Node3D.new()
		hinge.position = cut.kinds[kind]["hinge"]
		add_child(hinge)
		var mi := MeshInstance3D.new()
		mi.position = -hinge.position
		hinge.add_child(mi)
		panels[kind] = {"node": hinge, "mi": mi, "open": 0.0, "vel": 0.0, "rest": 0.0, "loose": false, "target": -1.0, "hold": 0.0}
	if not fresh:
		return
	refresh_split()
	_show_bays()
	_take_coat()


## Folie und Aufschrift (`TrafficEmergency.coat`) sitzen auf den Türen: Sie werden wie das Blech geteilt und hängen am Blatt.
func _take_coat() -> void:
	_give_coat()
	var em: Node = view.get_node_or_null("Einsatz") if car != null else view.get_parent().get_parent().get_node_or_null("Einsatz")
	if em == null:
		return
	for node: Node3D in em.get("coat"):
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			var parts := PanelCut.split_strip(_model, mi.mesh, panels.keys())
			for kind: String in parts:
				if kind == "":
					continue
				var piece := MeshInstance3D.new()
				piece.mesh = parts[kind]
				piece.material_override = mi.material_override
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				(panels[kind]["mi"] as Node3D).add_child(piece)
				_coat.append({"node": piece, "home": null})
			_coat.append({"node": mi, "home": em, "whole": mi.mesh})
			mi.mesh = parts.get("", null)
		else:
			var kind := cut._kind(node.position, Vector3(signf(node.position.x), 0, 0), "paint")
			if panels.has(kind):
				_coat.append({"node": node, "home": em, "at": node.transform})
				node.reparent(panels[kind]["mi"], false)


func _give_coat() -> void:
	for c: Dictionary in _coat:
		if not is_instance_valid(c["node"]):
			continue
		var node: Node3D = c["node"]
		if c["home"] == null or not is_instance_valid(c["home"]):
			node.queue_free()
		elif c.has("whole"):
			(node as MeshInstance3D).mesh = c["whole"]
		else:
			node.reparent(c["home"], false)
			node.transform = c["at"]
	_coat.clear()


## Karosserie ohne die losen Teile, die Teile einzeln daneben.
func refresh_split() -> void:
	var off := panels.keys()
	if car != null:
		car.car_damage.open_parts.clear()
		for k: String in off:
			car.car_damage.open_parts[k] = true
		car.car_damage.rebuild()
		car.show_body(true)
		return
	off.sort()
	if off.is_empty():
		view.mesh = _whole
	else:
		var s := PanelCut.split(_model, off)
		view.mesh = s["body"]
		for k: String in off:
			(panels[k]["mi"] as MeshInstance3D).mesh = s[k]
			_dress(panels[k]["mi"])
			_share(panels[k]["mi"])
	_dress(view)


## Schmutz, Wischerfeld und dergleichen stehen als Werte an der Karosserie, nicht im Material: Die Teile tragen dieselben.
const SHARED := ["schmutz", "wischen"]
func _share(mi: MeshInstance3D) -> void:
	for key: String in SHARED:
		var value: Variant = view.get_instance_shader_parameter(key)
		if value != null:
			mi.set_instance_shader_parameter(key, value)
	mi.set_instance_shader_parameter("blatt", 1.0)            # die Leute im Wagen schwenken nicht mit der Tür


func _dress(mi: MeshInstance3D) -> void:
	var pane: Material = view.get_meta("scheibe") if view.has_meta("scheibe") else null
	for s in mi.mesh.get_surface_count():
		var part: String = mi.mesh.surface_get_name(s)
		mi.set_surface_override_material(s, paint if part == "paint" and paint != null else (pane if part == "glass" else null))


## Das Glas der Karosserie hat ein eigenes Material bekommen (Einschüsse, Leute: `TrafficCarBody`); es gilt auch für offene Türen.
func redress() -> void:
	_dress(view)
	for k: String in panels:
		_dress(panels[k]["mi"])


## Nach jedem `CarDamage.rebuild`: die Teile haben neue Beulen.
func take_meshes() -> void:
	for k: String in panels:
		(panels[k]["mi"] as MeshInstance3D).mesh = car.car_damage.panel_meshes.get(k)
		_share(panels[k]["mi"])


func _show_bays() -> void:
	var want := {}
	for k: String in panels:
		want[cut.bays[k]] = true
	if car != null:
		for k: String in car.lost_parts:
			if cut.bays.has(k):
				want[cut.bays[k]] = true
	for bay: String in want:
		if not _bays.has(bay):
			var mi := MeshInstance3D.new()
			mi.mesh = PanelBay.mesh(cut, bay)
			mi.visibility_range_end = SHOW
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_bays[bay] = mi
	for bay: String in _bays.keys():
		if not want.has(bay):
			(_bays[bay] as Node).queue_free()
			_bays.erase(bay)


# ------------------------------------------------------------------------------------------------------ Bewegung

func _process(delta: float) -> void:
	if panels.is_empty():
		set_process(false)
		return
	delta = minf(delta, 0.05)
	_sound_t -= delta
	var force := Vector3(0, -9.8, 0)
	var wind := 0.0
	if car != null:
		var vel: Vector3 = car.linear_velocity
		_acc = _acc.lerp(((vel - _last_vel) / delta).limit_length(45.0), clampf(delta * 22.0, 0.0, 1.0))
		_last_vel = vel
		var to_car: Basis = car.global_transform.basis.inverse()
		force = to_car * (Vector3(0, -9.8, 0) - _acc)
		wind = (to_car * vel).z                      # negativ = vorwärts
	var busy := false
	var done: Array = []
	for kind: String in panels:
		var p: Dictionary = panels[kind]
		if float(p["target"]) >= 0.0:
			busy = true
			if float(p["hold"]) > 0.0:
				p["hold"] = float(p["hold"]) - delta
				if float(p["hold"]) <= 0.0:
					p["target"] = 0.0
			var goal := float(p["target"])
			var was := float(p["open"])
			var speed := float(cut.kinds[kind]["max"]) / OPEN_TIME * clampf(0.35 + absf(goal - was) * 2.2, 0.35, 1.0)
			p["open"] = move_toward(was, goal, speed * delta)
			if goal == 0.0 and was > 0.0 and float(p["open"]) == 0.0:
				_sound("res://assets/audio/feel/car_door_shut.wav", kind, -3.0)
				p["target"] = -1.0
				if car != null:
					done.append(kind)
				elif panels.values().all(func(q: Dictionary) -> bool: return float(q["open"]) == 0.0 and float(q["target"]) <= 0.0):
					done = panels.keys()
		elif bool(p["loose"]):
			busy = _pendulum(kind, p, force, wind, delta) or busy
		(p["node"] as Node3D).transform.basis = Basis(cut.kinds[kind]["axis"], float(p["open"]))
	if not done.is_empty():
		_give_coat()
	for kind: String in done:                        # zu: wieder ein Stück mit der Karosserie
		(panels[kind]["node"] as Node).queue_free()
		panels.erase(kind)
	if not done.is_empty():
		refresh_split()
		_show_bays()
		if panels.is_empty():
			name = "Klappen_zu"
			queue_free()
			return
		_take_coat()
	if not busy and car != null and car.linear_velocity.length_squared() < 0.04:
		set_process(car.driven)


## Ein Bild Pendel. Liefert, ob sich noch etwas bewegt.
func _pendulum(kind: String, p: Dictionary, force: Vector3, wind: float, delta: float) -> bool:
	var e: Dictionary = cut.kinds[kind]
	var axis: Vector3 = e["axis"]
	var a := float(p["open"])
	var arm: Vector3 = Basis(axis, a) * ((e["mid"] as Vector3) - (e["hinge"] as Vector3))
	arm -= axis * arm.dot(axis)
	var way := axis.cross(arm)                       # Bewegung der Mitte je rad
	var len2 := maxf(arm.length_squared(), 0.02) * 1.33
	var pull := force.dot(way) / len2
	var fast := absf(wind)
	if kind == "hood":
		pull += -signf(wind) * wind * wind * (0.016 + 0.05 * sin(minf(a, 1.4)))       # der Fahrtwind greift darunter
	elif kind == "trunk":
		pull += 9.8 * absf(way.y) / len2 * (1.06 if a > 0.25 else 0.86)               # Gasdruckfedern tragen sie fast
		pull -= wind * wind * 0.02 * sin(a)
	else:
		pull -= signf(-wind) * wind * wind * 0.022 * sin(a)                            # der Fahrtwind drückt Türen zu
	var rest := float(p["rest"])
	if fast > 2.0 and a < rest + 0.05:                                                # klappert am Schloss
		pull += randf_range(-1.0, 1.0) * minf(fast, 14.0) * (0.9 if kind == "hood" else 1.5)
	var vel := float(p["vel"]) + pull * delta
	vel *= exp(-(1.5 if kind == "trunk" else 0.55) * delta)
	a += vel * delta
	var top := float(e["max"])
	if a < rest and vel <= 0.0:
		a = rest
		if vel < -0.7:
			_bang(kind, -vel)
		vel = -vel * 0.30 if vel < -0.25 else 0.0
	elif a > top:
		a = top
		if vel > 1.0:
			_bang(kind, vel)
		vel = -vel * 0.35
	p["vel"] = vel
	p["open"] = a
	return absf(vel) > 0.02 or fast > 0.3


func _bang(kind: String, hard: float) -> void:
	hits += 1
	if _sound_t > 0.0:
		return
	_sound_t = 0.11
	CarSounds.play(self, "rattle_%d" % (randi() % 3), (panels[kind]["mi"] as Node3D).to_global(cut.kinds[kind]["mid"]), lerpf(-16.0, 0.0, clampf(hard / 5.0, 0.0, 1.0)), 40.0)


func _sound(path: String, kind: String, db: float) -> void:
	CarSounds.play(self, path, view.to_global(cut.kinds[kind]["mid"]), db, 35.0)


## Zustand für den Spielstand und zurück.
func loose_kinds() -> Array:
	return panels.keys().filter(func(k: String) -> bool: return bool(panels[k]["loose"]))
