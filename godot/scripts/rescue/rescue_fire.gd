class_name RescueFire
extends RefCounted
## Der Brandteil eines Einsatzes (`RescueJob.fire`): wo die Mannschaft steht, Schlauch, Strahl, Feuerlöscher und Absperrkegel. Die Reihenfolge der
## Handgriffe steht wie beim Rettungsdienst in `rescue_tasks.gd`, das Feuer selbst gehört dem System `carfire` (über `fire_target.gd`).

const B := preload("res://scripts/rescue/rescue_balance.gd")
const Kit := preload("res://scripts/rescue/rescue_kit.gd")
const Target := preload("res://scripts/rescue/fire_target.gd")

var job
var target                                 # `fire_target.gd`
var atk := Transform3D.IDENTITY            # Standplatz am Rohr, +Z zeigt zum Feuer
var hose: RescueHose
var jet: RescueJet
var link: MeshInstance3D                   # kurzer Schlauch am Feuerlöscher
var left := 0.0                            # Rest im Feuerlöscher
var coil: Node3D
var full := 0.0                            # Länge des Schlauchs beim Einrollen
var sprayed := 0.0
var landed := 0.0                          # s, in denen der Strahl das Feuer wirklich traf (Prüfung)
var empty := false
var _lock := false
var _t := 0.0
var _spraying := {}                        # wer in diesem Schritt am Rohr ist
var _held := false
var _at := Vector3.ZERO                    # letzter Ort des Feuers


func setup(owner_job, node: Node3D) -> void:
	job = owner_job
	target = Target.of(node)
	left = B.EXT_TOTAL
	_at = target.aim()


## Platz am Rohr suchen: auf der Seite des Wagens, mit freier Sicht. false = keiner zu finden.
func place(extinguisher: bool) -> bool:
	var ground := Vector3(_at.x, 0, _at.z)
	var rear: Vector3 = job.frame("rear").origin
	var dist := maxf(target.radius() + (B.EXT_RANGE if extinguisher else B.SPRAY_RANGE) - 1.2, target.keep_off())
	if not extinguisher:
		dist = minf(dist, B.JET_REACH)
	var base := atan2(rear.x - ground.x, rear.z - ground.z)
	var best := -1.0
	for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2, PI]:
		var yaw := base + turn
		var p := ground + Vector3(sin(yaw), 0, cos(yaw)) * dist
		p.y = job._ground(p + Vector3(0, 0.5, 0))
		if not _free(p) or not _sees(p + Vector3(0, 1.2, 0)):
			continue
		var score := 4.0 - absf(turn) - p.distance_to(rear) * 0.05
		if score > best:
			best = score
			atk = Transform3D(Basis(Vector3.UP, atan2(ground.x - p.x, ground.z - p.z)), p)
	if best < 0.0:
		return false
	return extinguisher or job.flat(atk.origin, rear) < B.HOSE_MAX - 3.0


func _free(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.35
	c.height = 1.3
	q.shape = c
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.0, 0))
	q.collision_mask = 1 | 4
	return job.world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _sees(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p, _at + (p - _at).normalized() * 0.8, 1)
	return job.world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# --- Bezüge und Griffe ----------------------------------------------------------------------------------------------------

func frame(f: String) -> Transform3D:
	var c: Transform3D = job.car_xf.call()
	match f:
		"side":
			return c * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.262, 0, 0.38))
		"atk":
			return atk
		"fire":
			return Transform3D(atk.basis, Vector3(_at.x, 0, _at.z))
		"coil":
			var rear: Transform3D = job.frame("rear")
			var p := rear * Vector3(-0.36, 0, 1.35)
			p.y = job._ground(p + Vector3(0, 0.4, 0))
			return Transform3D(rear.basis, p)
	return c


func grip(n: String, who) -> Dictionary:
	var fig := Transform3D(Basis(Vector3.UP, who.ped.look_yaw), who.ped.global_position)
	match n:
		"shutter_rear_l", "shutter_rear_r", "shutter_side_l", "shutter_side_r":
			var rear := n.contains("rear")
			var d: Dictionary = (Kit.points()["firetruck"] as Dictionary)["heck" if rear else "seite"]
			var v: float = job.value("shutter_rear" if rear else "shutter_side")
			var p := Kit.vec(d["griff_zu"]) + Vector3(0, float(d["hub"]) * v, 0)
			p.y = minf(p.y, who.ped.global_position.y + 1.86)             # den Rest gibt der Schwung
			var at: Vector3 = (job.car_xf.call() as Transform3D) * p
			return {"at": at + fig.basis.x * (0.14 if n.ends_with("_l") else -0.14), "style": "under" if v < 0.5 else "push"}
		"own_nozzle":
			return {"at": fig * Vector3(-0.1, 1.02 + sin(_t * 9.0) * 0.004 * _power(), 0.3 - 0.02 * _power()), "style": "fist"}
		"nozzle_l":
			var pr: Node3D = job.prop("Strahlrohr")
			return {"at": pr.global_transform * (Kit.point("Strahlrohr", "zweite_hand") + Vector3(0, -0.03, 0)), "style": "pole"}
		"hose_l", "hose_r":
			var k := 0.62 if n == "hose_l" else 0.95
			return {"at": hose.tip + hose.tip_dir * k + Vector3(0, -0.1 * k, 0), "style": "pole"}
		"own_duese":
			return {"at": fig * Vector3(0.05, 1.05, 0.36), "style": "fist"}
		"coil_l", "coil_r":
			var r := 0.21 * coil.scale.y
			return {"at": coil.global_position + fig.basis.x * (0.07 if n == "coil_l" else -0.07) + Vector3(0, r * (0.75 + 0.2 * sin(_t * 6.0 + (0.0 if n == "coil_l" else PI))), 0), "style": "side"}
	return {"at": fig * Vector3(0, 1, 0.3), "style": "flat"}


func _power() -> float:
	return jet.power if jet != null else 0.0


# --- Ereignisse -----------------------------------------------------------------------------------------------------------

func call_event(what: String, who) -> void:
	match what:
		"hose_on":
			hose = RescueHose.new()
			job.world.add_child(hose)
			var c: Transform3D = job.car_xf.call()
			var d: Dictionary = (Kit.points()["firetruck"] as Dictionary)["pumpe"]
			hose.begin(c * Kit.vec(d["abgang"]), c.basis * Vector3(0, 0, 1), job._ground(job.frame("rear") * Vector3(-0.36, 0.4, 0.5)) + 0.005)
			_held = true
		"ext_on":
			link = RescueHose.new()
			job.world.add_child(link)
			var n: Node3D = job._make_prop("Loescher_Duese", job.prop("Loescher").global_transform * Transform3D(Basis.IDENTITY, Vector3(0.05, 0.3, 0.1)))
			n.visible = true
			who.pose.free_hand("L")
			who.pose.attach("L", n, Vector3.ZERO)
		"ext_off":
			who.pose.detach("L")
			var n: Node3D = job.prop("Loescher_Duese")
			if n != null:
				n.queue_free()
				job.props.erase("Loescher_Duese")
			if link != null:
				link.queue_free()
				link = null
		"nozzle_down":
			_held = false
			var e: Vector3 = job.prop("Strahlrohr").global_transform * Kit.point("Strahlrohr", "anschluss")
			hose.reach(Vector3(e.x, job._ground(e + Vector3(0, 0.4, 0)) + 0.005, e.z))
		"coil_on":
			full = hose.length()
			coil = job._make_prop("Schlauchrolle", frame("coil"))
			coil.visible = true
			_roll(0.0)
		"coil_off":
			var c: Node3D = job.prop("Schlauchrolle")
			if c != null:
				c.scale = Vector3.ONE


## Ein Ding der Feuerwehr hat sich bewegt
func thing(n: String, v: float) -> void:
	if n == "roll" and hose != null:
		_roll(v)


## Einrollen: Das freie Ende läuft den gelegten Weg zurück, die Rolle wächst
func _roll(v: float) -> void:
	hose.cut(maxf(full * (1.0 - v), 0.05))
	var s := lerpf(0.35, 1.0, sqrt(v))
	var f := frame("coil")
	coil.global_transform = Transform3D(f.basis * Basis(Vector3.RIGHT, -v * full * 1.6) * Basis.from_scale(Vector3(1, s, s)), f.origin + Vector3(0, 0.21 * s, 0))
	var pr: Node3D = job.prop("Strahlrohr")
	if pr != null:
		var e := hose.trail[hose.trail.size() - 1]
		var b := hose.at(maxf(hose.length() - 0.4, 0.0))
		var d := e - b
		if d.length() > 0.05:
			pr.global_transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.z).normalized()), e + Vector3(0, 0.04, 0))
		if v >= 0.97:                                              # steckt jetzt in der Rolle und kommt nicht wieder zum Vorschein
			job.props.erase("Strahlrohr")
			pr.queue_free()
	hose.visible = v < 0.995


# --- Löschen --------------------------------------------------------------------------------------------------------------

## Ein Schritt am Rohr. true = das Feuer ist aus (oder der Löscher leer).
func spray(who, tool_kind: String, delta: float) -> bool:
	if jet == null:
		jet = RescueJet.new("water" if tool_kind == "water" else "powder")
		job.world.add_child(jet)
	if target.valid():
		_at = target.aim()
	var out: bool = target.is_out() or empty
	jet.on = not out
	if hose != null:
		hose.pressure = move_toward(hose.pressure, 0.0 if out else 1.0, delta)
	_spraying[who.role] = true
	var tool: Node3D = job.prop("Strahlrohr" if tool_kind == "water" else "Loescher_Duese")
	if tool == null:
		return true
	var swing: Vector3 = atk.basis.x * sin(_t * 1.1) * target.radius() * 0.45 + Vector3(0, sin(_t * 0.7) * 0.15, 0)
	var to: Vector3 = _at + swing
	var muzzle := tool.global_transform * Kit.point("Strahlrohr" if tool_kind == "water" else "Loescher_Duese", "muendung")
	var want := RescueJet.aim(muzzle, to) if tool_kind == "water" else (to - muzzle).normalized()
	var slot := "R" if tool_kind == "water" else "L"
	if who.pose.carry.has(slot):
		var local := Basis(Vector3.UP, who.ped.look_yaw).inverse() * want
		var c: Dictionary = who.pose.carry[slot]
		var now: Basis = c["turn"]
		c["turn"] = Basis(now.get_rotation_quaternion().slerp(Basis.looking_at(local).get_rotation_quaternion(), clampf(delta * 6.0, 0.0, 1.0)))
	jet.update(muzzle, -tool.global_basis.z.normalized(), to, delta)
	if jet.on and jet.power > 0.7:
		var amount := (B.SPRAY_POWER * _spraying.size() if tool_kind == "water" else B.EXT_POWER) * delta
		if tool_kind != "water":
			amount = minf(amount, left)
			left -= amount
			empty = left <= 0.0
		sprayed += amount
		if job.flat(jet.hit, _at) < target.radius() + 0.9:
			landed += delta
		target.douse(jet.hit if tool_kind == "water" else to, amount, "water" if tool_kind == "water" else "powder", who.ped)
	if out:
		job.things["fire"] = 1.0
	return out and jet.power <= 0.01


func tick(delta: float) -> void:
	_t += delta
	var pr: Node3D = job.prop("Strahlrohr")
	if hose != null and pr != null:
		hose.tip = pr.global_transform * Kit.point("Strahlrohr", "anschluss")
		hose.tip_dir = pr.global_basis.z.normalized()
		if _held:
			hose.drag(hose.tip, RescueHose.SLACK, job._ground)
		elif not job.moving("roll") and job.value("roll") <= 0.0:
			hose.tip = Vector3(hose.tip.x, pr.global_position.y + 0.04, hose.tip.z)
		hose.redraw(_held)
	if link != null and job.prop("Loescher") != null and job.prop("Loescher_Duese") != null:
		var a: Vector3 = job.prop("Loescher").global_transform * Kit.point("Loescher", "schlauch")
		var b: Vector3 = job.prop("Loescher_Duese").global_transform * Kit.point("Loescher_Duese", "schlauch")
		(link as RescueHose).link(a, b)
	if jet != null and _spraying.is_empty():
		jet.on = false
		jet.update(jet.hit, Vector3.DOWN, jet.hit, delta)
	_spraying.clear()


func help(who) -> void:
	_spraying[who.role] = true


func clean(keep: bool) -> void:
	for n in [jet, link]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	if hose != null and is_instance_valid(hose):
		if keep and hose.visible:
			hose.pressure = 0.0
			hose.redraw(false)
			hose.get_tree().create_timer(B.LOOSE_KEEP).timeout.connect(hose.queue_free)
		else:
			hose.queue_free()
