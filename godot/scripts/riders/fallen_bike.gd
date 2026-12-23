class_name FallenBike
extends RigidBody3D
## Ein Rad oder Roller ohne Fahrer als echtes Physikobjekt (Auftrag 55, Strang „riders“): Der Fahrer wurde abgeworfen, das Rad
## rutscht mit dem Tempo von eben weiter, kippt zur Seite, die Räder drehen noch kurz, es prallt an Bordstein und Auto ab und
## bleibt liegen. Das Modell (`TwoWheeler`, vom Verkehr übernommen) hängt als reine Darstellung darunter. Liegt das Rad ruhig
## (`BIKE_SETTLE_TIME`) oder ist es zu lange unterwegs (`BIKE_MAX_AGE`), meldet es `settled`; das System macht daraus ein ganz
## normales Rad am Boden (`Riding.adopt`), das der Spieler wieder aufheben und fahren kann.
##
## Form: eine hohe, dünne Platte (der Rahmen mit den Rädern) plus Lenker und Sattel oben. Die Platte steht auf der Kante nicht
## stabil und kippt, der Lenker verhindert ein Liegen ganz flach: so landet das Rad in etwa so, wie `TwoWheeler.tip_over` es
## zeigt (Neigung `LAY_ANGLE`), und der Wechsel zum Rad am Boden springt nicht sichtbar.

signal settled(bike: FallenBike)

const LAYER := 32                       # Ebene der Gegenstände (wie `PhysProps.LAYER`; hier als eigene Zahl, ohne das andere zu kennen)
## Nur die Welt (1). Nicht der Fahrer (Ragdoll-Knochen, 16): Er sitzt beim Abwurf noch auf dem Rad, die Formen überlappen, und die
## Physik würde beide wegschleudern. Auch keine Fahrzeuge (4): Autos des Verkehrs sind bewegte Körper ohne Masse, ein Wagen hinter
## dem Rad würde es wie ein Schneepflug vor sich herschieben. Sie halten vor liegenden Rädern an (Hindernisliste) oder fahren darüber.
const MASK := 1
const MAX_SPEED := 14.0                 # m/s: alles darüber ist ein Physikfehler (Überlappung) und wird gekappt
const MAX_SPIN := 16.0                  # rad/s

var kind := "bike"
var two: TwoWheeler                     # das Modell (Darstellung)
var age := 0.0
var spin := 0.0                         # Raddrehung (rad/s), klingt ab
var side := 1.0                         # Seite, auf die es gekippt ist (+1: rechte Seite oben)
var is_settled := false
var _lifts := 0
var tips := false                       # ein angestoßenes Rad: kippt von selbst um
var wrecked := false                    # von einem Auto zerstört (`RunOver`, Auftrag 65): bleibt Wrack, niemand steigt mehr auf
var parked := false                     # steht noch schlafend an seinem Platz und wartet auf den Stoß eines Autos (`stand`)
var rest_time := 0.0
var _wheel_r := 0.34
var _last_impact_ms := 0
var _prev_v := Vector3.ZERO


## `model`: das TwoWheeler-Modell aus dem Verkehr (Fahrer schon heraus). `xf`: Lage des Rades (Ursprung auf dem Boden zwischen den
## Rädern, vorn = −Z). `vel`: Tempo des Rades (m/s) beim Abwurf.
func setup(model: TwoWheeler, kind_name: String, xf: Transform3D, vel: Vector3, tumble_side: float) -> void:
	kind = kind_name
	two = model
	side = tumble_side
	name = "Gestuerztes%s" % {"bike": "Rad", "motorbike": "Motorrad", "moped": "Moped"}.get(kind, "Roller")
	add_to_group("physprops")
	add_to_group("road_obstacles")
	add_to_group("fallen_bikes")
	collision_layer = LAYER
	collision_mask = MASK
	mass = float({"bike": RidersBalance.BIKE_MASS, "motorbike": RidersBalance.MOTORBIKE_MASS, "moped": RidersBalance.MOPED_MASS}.get(kind, RidersBalance.SCOOTER_MASS))
	linear_damp = RidersBalance.BIKE_LINEAR_DAMP
	angular_damp = RidersBalance.BIKE_ANGULAR_DAMP
	continuous_cd = true
	can_sleep = true
	contact_monitor = false
	var mat := PhysicsMaterial.new()
	mat.friction = RidersBalance.BIKE_FRICTION
	mat.bounce = RidersBalance.BIKE_BOUNCE
	physics_material_override = mat
	_wheel_r = float(model.spec["wheel_r"])
	# Rahmen und Räder als dünne hohe Platte (x schmal, y hoch, z lang); Lenker und Sattel als schmale Balken oben
	var plate := CollisionShape3D.new()
	var pb := BoxShape3D.new()
	pb.size = Vector3(0.14, 0.78, 1.5) if kind == "bike" else (Vector3(0.3, 0.72, 1.9 if kind == "motorbike" else 1.6) if kind in ["motorbike", "moped"] else Vector3(0.14, 0.72, 1.2))
	plate.shape = pb
	plate.position = Vector3(0, pb.size.y * 0.5, 0)
	add_child(plate)
	var bar := CollisionShape3D.new()
	var bb := BoxShape3D.new()
	bb.size = Vector3(0.62, 0.07, 0.07)
	bar.shape = bb
	bar.position = Vector3(0, 0.99 if kind == "bike" else 1.02, -0.46 if kind == "bike" else -0.4)
	add_child(bar)
	var sad := CollisionShape3D.new()
	var sb := BoxShape3D.new()
	sb.size = Vector3(0.16, 0.08, 0.28)
	sad.shape = sb
	sad.position = Vector3(0, 0.95, 0.2)
	add_child(sad)
	# Darstellung: das Modell sitzt im Ursprung des Körpers
	model.transform = Transform3D.IDENTITY
	add_child(model)
	global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.04, 0))       # etwas über dem Boden, nie darin
	var fwd := -xf.basis.z
	var keep := RidersBalance.BIKE_KEEP_SPEED
	linear_velocity = Vector3(vel.x, 0.0, vel.z) * keep
	# Drehung um die Fahrtachse: kippt auf die gewählte Seite (Rechtsdrehung um −Z lässt die rechte Seite nach unten)
	angular_velocity = fwd * (-tumble_side * RidersBalance.BIKE_TUMBLE)
	spin = absf(vel.dot(Vector3(fwd.x, 0.0, fwd.z))) / _wheel_r
	_prev_v = linear_velocity


## Als stehendes (oder liegendes) Rad ohne Fahrer, das schläft, bis ein Fahrzeug es trifft (Auftrag 63, `ObstaclesSystem`): Anders als nach
## einem Abwurf sieht es Fahrzeuge und andere Gegenstände.
func stand(model: TwoWheeler, kind_name: String, xf: Transform3D) -> void:
	setup(model, kind_name, xf, Vector3.ZERO, 0.0)
	collision_mask = 1 | LAYER              # Autos treffen es nur über das gezeichnete Blech (`RunOver`), nie über den groben Kasten
	# Ohne Schwerkraft, solange es nur wartet: Sonst sackte es die 12 mm auf den Boden, galt als angestoßen und kippte um, ohne dass
	# jemand es berührt hatte (Auftrag 66). Kippt ein anderes dagegen, bewegt es sich und wacht von selbst auf.
	gravity_scale = 0.0
	parked = true
	remove_from_group("road_obstacles")
	global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3(0, 0.012, 0))
	sleeping = true


## Etwas hat es berührt: ab jetzt fällt es wie jeder andere Körper.
func wake() -> void:
	gravity_scale = 1.0
	sleeping = false
	if parked:
		parked = false
		side = 1.0 if linear_velocity.dot(global_transform.basis.x) < 0.0 else -1.0
		add_to_group("road_obstacles")
		tips = true


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if state.linear_velocity.length() > MAX_SPEED:
		state.linear_velocity = state.linear_velocity.normalized() * MAX_SPEED
	if state.angular_velocity.length() > MAX_SPIN:
		state.angular_velocity = state.angular_velocity.normalized() * MAX_SPIN


func _physics_process(delta: float) -> void:
	if is_settled:
		return
	if parked:
		if sleeping or (linear_velocity.length() < 0.25 and angular_velocity.length() < 0.4):
			return
		wake()
	if tips and age < 8.0 and global_transform.basis.y.y > 0.45:
		# niemand hält es mehr: Es kippt dorthin, wohin es schon neigt, statt auf seiner schmalen Kante weiterzurollen
		var ax := -global_transform.basis.z
		var lean := global_transform.basis.x.y
		var to := signf(lean) if absf(lean) > 0.05 else side        # +1: die rechte Seite steigt, es fällt nach links
		var turning := angular_velocity.dot(ax) * -to
		if turning < 3.0:
			sleeping = false
			angular_velocity -= ax * to * (3.0 - turning)        # auf einmal: Kleine Schritte schluckt der Kontakt am Boden
	age += delta
	var v := linear_velocity
	var still := v.length() < RidersBalance.BIKE_SETTLE_SPEED and angular_velocity.length() < 0.35
	rest_time = rest_time + delta if still else 0.0
	# Aufprall hörbar machen (gedrosselt)
	var dv := (v - _prev_v).length()
	_prev_v = v
	if dv > 2.4 and Time.get_ticks_msec() - _last_impact_ms > 300:
		_last_impact_ms = Time.get_ticks_msec()
		Sfx.play_at("thud", global_position, clampf(-14.0 + dv * 1.4, -14.0, -3.0))
	if (rest_time >= RidersBalance.BIKE_SETTLE_TIME and age > 0.5) or age >= RidersBalance.BIKE_MAX_AGE:
		if _lifts < 3 and raise(self):
			_lifts += 1                       # steckte im Boden: noch einmal zur Ruhe kommen lassen
			rest_time = 0.0
			return
		is_settled = true
		if not wrecked:
			settled.emit(self)


## Steckt der Körper mehr als 3 cm im Boden (dünne Platten schlafen dort gern ein), hebt ihn das heraus. Gemessen unter seinem tiefsten Punkt.
static func raise(b: RigidBody3D) -> bool:
	var deep := Vector3(0, INF, 0)
	for ch in b.get_children():
		var cs := ch as CollisionShape3D
		if cs == null or cs.disabled:
			continue
		var pts: PackedVector3Array = []
		if cs.shape is ConvexPolygonShape3D:
			pts = (cs.shape as ConvexPolygonShape3D).points
		elif cs.shape is BoxShape3D:
			var h := (cs.shape as BoxShape3D).size * 0.5
			for i in 8:
				pts.append(Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
		var xf := b.global_transform * cs.transform
		for v in pts:
			var w := xf * v
			if w.y < deep.y:
				deep = w
	if deep.y == INF:
		return false
	var ray := PhysicsRayQueryParameters3D.create(deep + Vector3(0, 0.9, 0), deep, 1, [b.get_rid()])
	var hit := b.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit["position"].y - deep.y < 0.03:
		return false
	b.global_position.y += hit["position"].y - deep.y + 0.01
	b.sleeping = false
	return true


func _process(delta: float) -> void:
	if two == null or is_settled:
		return
	spin *= exp(-RidersBalance.WHEEL_SPIN_DECAY * delta)
	if two.wheel_r != null:
		two.wheel_r.rotation.x -= spin * delta
	if two.wheel_f != null:
		two.wheel_f.rotation.x -= spin * delta


## Für die Verkehrsrechnung: ein Hindernis, solange das Rad auf der Fahrbahn liegt.
func obstacle_info() -> Dictionary:
	if wrecked or age > ObstaclesBalance.LIE_BLOCKS:
		return {}                               # nach ein paar Sekunden fährt der Verkehr darüber (`RunOver`)
	var f := -global_transform.basis.z
	var d := Vector2(f.x, f.z)
	if d.length() < 0.01:
		d = Vector2.RIGHT
	return {"pos": Vector2(global_position.x, global_position.z), "dir": d.normalized(), "hl": 1.05 if kind == "motorbike" else 0.9, "hw": 0.5, "kind": "ped"}


## Seite, auf der das Rad liegt: +1, wenn seine rechte Seite oben ist, −1 sonst; 0, wenn es noch aufrecht steht.
func lying_side() -> float:
	var b := global_transform.basis
	if b.y.y > 0.8:
		return 0.0
	return 1.0 if b.x.y >= 0.0 else -1.0


## Stoß von außen (Schuss, Schlag, Fahrzeug): das Rad rutscht weiter.
func shove(impulse_velocity: Vector3) -> void:
	if is_settled:
		return
	linear_velocity += impulse_velocity
	wake()
