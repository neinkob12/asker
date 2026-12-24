class_name Parasol
extends PhysProps.PropBody
## Ein Sonnenschirm als Körper (Auftrag 66, docs/kontakt.md): schwerer Fuß, dünner Mast, Dach aus Stoff. Leicht angestoßen wackelt er und
## stellt sich wieder auf, sonst kippt er, der Mast knickt, reißt vom Fuß oder verliert das Dach (`ObstaclesBalance.PARASOL_STAGES`). Fällt
## er, klappt das Dach zusammen. Aufrecht stößt man nur an Mast und Fuß, unter dem Dach ist Platz.
## Ursprung am Boden unter dem Mast. Gebaut und aufgeräumt von `FrontThings`.

const B := preload("res://scripts/obstacles/obstacles_balance.gd")
const TOP := 2.8                          # Spitze des Stoffs: Hier hängt das Dach am Mast
const FOOT := Vector3(0.5, 0.07, 0.5)     # etwas kleiner als die Platte, damit Stühle daneben Platz haben
const MAST_R := 0.04
const MAST_LOW := 0.3
const KNICK := 0.62                       # Höhe des Knicks: Stoßstange
const SWAY := {"k": 150.0, "damp": 2.6, "take": 1.5, "max": 0.12}      # Feder, Dämpfung, Anteil am Stoß, größter Ausschlag (rad)
const TIPPED := 0.82                      # Neigung (Kosinus), ab der er fällt und das Dach zuklappt

signal broke(part: RigidBody3D)           # ein Teil ist abgerissen (Fuß, Dach)

var open := true
var stage := 0
var fold := 0.0                           # 0 aufgespannt, 1 zusammengeklappt
var falling := false
var foot: MeshInstance3D
var low: MeshInstance3D                   # Mast bis zum Knick (heil: ganz)
var high: MeshInstance3D                  # Mast darüber, erst nach dem Knick
var roof: MeshInstance3D
var _bend := Basis.IDENTITY
var _sway := Vector2.ZERO                 # Mast und Dach federn nach einem Rempler (rad um x und z der Welt) …
var _sway_v := Vector2.ZERO
var _rush := 1.0
var _tip := 0.0                           # s: so lange kippt er weiter, auch wenn ihn etwas unten festhält
var _tip_spin := Vector3.ZERO
var _shoved := false                     # geschoben statt vom Blech getroffen: wird er noch schneller, bricht er weiter
var _last_v := Vector3.ZERO
var _foot_shape: CollisionShape3D
var _mast_shape: CollisionShape3D
var _roof_shape: CollisionShape3D


func setup(meshes: Dictionary, is_open: bool) -> void:
	open = is_open
	kind = "parasol"
	name = "Sonnenschirm"
	collision_layer = PhysProps.LAYER
	collision_mask = 1 | PhysProps.LAYER
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp = 0.12
	angular_damp = 0.7
	height = 2.6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.05
	physics_material_override = pm
	foot = _part(meshes["foot"])
	low = _part(meshes["mast"])
	roof = _part(meshes["roof"])
	_foot_shape = _shape(BoxShape3D.new(), Vector3(0, FOOT.y * 0.5, 0))
	(_foot_shape.shape as BoxShape3D).size = FOOT
	_mast_shape = _shape(CapsuleShape3D.new(), Vector3(0, (0.1 + 2.5) * 0.5, 0))
	(_mast_shape.shape as CapsuleShape3D).radius = MAST_R
	(_mast_shape.shape as CapsuleShape3D).height = 2.4
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_weigh()
	_outline()
	add_to_group("physprops")
	add_to_group("front_loose")


func _part(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	return mi


func _shape(s: Shape3D, at: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.position = at
	add_child(cs)
	return cs


func _weigh() -> void:
	var m := 0.0
	var at := Vector3.ZERO
	var rows := [[foot, B.PARASOL_MASS["foot"], 0.06], [low, B.PARASOL_MASS["mast"], 1.4], [roof, B.PARASOL_MASS["roof"], 2.3 if open else 1.7]]
	for r: Array in rows:
		if r[0] != null:
			m += float(r[1])
			at.y += float(r[1]) * float(r[2])
	mass = m
	com = at / m
	center_of_mass = com


## Umriss für `ContactShape`: Platte, Mast, Dach, so wie sie gerade stehen; und der Platz, um den Leute herumgehen.
func _outline() -> void:
	var slabs: Array = []
	if foot != null:
		slabs.append(_ring(0.31, 0.31, 0.0, 0.07))
	slabs.append(_ring(MAST_R, MAST_R, MAST_LOW if foot == null else 0.07, 2.75))
	if roof != null:
		var r := lerpf(1.5, 0.2, fold) if open else 0.17
		slabs.append(_ring(r, r, lerpf(2.09, 1.35, fold) if open else 0.78, 2.94 if open else 2.7))
	set_meta("contact_slabs", slabs)
	set_meta("contact_key", "schirm|%s|%d|%d|%d" % [open, stage, int(fold > 0.5), int(roof != null)])
	set_meta("walk_box", AABB(Vector3(-0.31, 0, -0.31), Vector3(0.62, 2.0, 0.62)) if not falling else AABB(Vector3(-0.2, 0.0, -0.2), Vector3(0.4, 2.8, 0.4)))


static func _ring(rx: float, rz: float, y0: float, y1: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for y: float in [y0, y1]:
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			out.append(Vector3(s.x * rx, y, s.y * rz))
	return out


static func stage_of(speed: float) -> int:
	var out := 0
	for i in B.PARASOL_STAGES.size():
		if speed >= float(B.PARASOL_STAGES[i][1]):
			out = i
	return out


## Von einem Fahrzeug getroffen (`RunOver`). Der Mast wird unten mitgenommen und fällt in Fahrtrichtung, also vom Wagen weg.
func struck(vel: Vector3, speed: float, _at: Vector3) -> bool:
	var dir := Vector3(vel.x, 0, vel.z).normalized()
	var turn := Vector3.UP.cross(dir)
	sleeping = false
	if global_basis.y.y < 0.5:                       # liegt schon: rutscht ein Stück mit
		linear_velocity = vel * 0.6
		return true
	var s := stage_of(speed)
	if s == 0:
		angular_velocity += turn * speed * 0.6
		return true
	_break(s, dir, vel)
	var spin := clampf(1.6 + speed * 0.32, 2.0, 7.0)
	linear_velocity = vel * (1.12 if s >= 3 else 1.0) + Vector3(0, minf(speed * 0.16, 3.2) if s >= 3 else 0.0, 0)
	_rush = 1.0 + speed * 0.12                       # je heftiger der Stoß, desto schneller schlägt der Stoff zusammen
	_tip = 1.2
	_tip_spin = turn * spin
	angular_velocity = turn * spin + Vector3.UP * randf_range(-1.0, 1.0) * minf(speed * 0.12, 1.5)
	return true


## Druckwelle einer Explosion, `share` 0 bis 1 nach Abstand: Das Dach fängt sie wie ein Segel.
func blasted(dir: Vector3, share: float) -> void:
	var push := Vector3(dir.x, 0, dir.z).normalized()
	var s := stage_of(share * 18.0)
	if s > 0:
		_break(s, push, push * share * 12.0)
		angular_velocity += Vector3.UP.cross(push) * (2.0 + share * 4.0)


func _break(s: int, dir: Vector3, vel: Vector3) -> void:
	stage = maxi(stage, s)
	falling = true
	_pose()
	if s >= 2 and high == null:
		_kink(dir, randf_range(0.35, 0.75) if s == 2 else randf_range(0.12, 0.35))
	if s >= 3 and foot != null:
		_lose_foot(vel)
	if s >= 4 and roof != null and open:
		_lose_roof(vel)
	_weigh()
	_outline()


## Der Mast knickt auf Höhe der Stoßstange, oben geht es in Fahrtrichtung weiter.
func _kink(dir: Vector3, angle: float) -> void:
	var axis := (global_basis.inverse() * Vector3.UP.cross(dir)).normalized()
	_bend = Basis(axis, angle)
	var box := low.mesh.get_aabb()
	var y0 := box.position.y
	var k := (KNICK - y0) / box.size.y
	if box.end.y > KNICK + 0.1:
		high = _part(low.mesh)
		low.transform = Transform3D(Basis.from_scale(Vector3(1, k, 1)), Vector3(0, y0 * (1.0 - k), 0))
	_mast_shape.transform = _above() * Transform3D(Basis.IDENTITY, Vector3(0, (KNICK + 2.6) * 0.5, 0))
	(_mast_shape.shape as CapsuleShape3D).height = 2.6 - KNICK
	_pose()


## Lage dessen, was über dem Knick sitzt.
func _above() -> Transform3D:
	return Transform3D(_bend, Vector3(0, KNICK, 0) - _bend * Vector3(0, KNICK, 0))


func _pose() -> void:
	if stage == 0 and not falling:
		var b := global_basis.orthonormalized()
		var lean := Basis.from_euler(Vector3(_sway.x, 0, _sway.y))
		var t := Transform3D(b.inverse() * lean * b, Vector3.ZERO)
		t.origin = Vector3(0, MAST_LOW, 0) - t.basis * Vector3(0, MAST_LOW, 0)
		low.transform = t
		var up := Vector3(lerpf(1.0, 0.15, fold), lerpf(1.0, 1.9, fold), lerpf(1.0, 0.15, fold)) if open else Vector3.ONE      # Auftrag 69: nachts zugeklappt
		roof.transform = t * Transform3D(Basis.from_scale(up), Vector3(0, TOP * (1.0 - up.y), 0))
		return
	if high != null:
		var box := low.mesh.get_aabb()
		var k := (box.end.y - KNICK) / box.size.y
		high.transform = _above() * Transform3D(Basis.from_scale(Vector3(1, k, 1)), Vector3(0, box.end.y * (1.0 - k), 0))
	if roof != null:
		var sc := Vector3(lerpf(1.0, 0.15, fold), lerpf(1.0, 1.9, fold), lerpf(1.0, 0.15, fold)) if open else Vector3.ONE
		roof.transform = _above() * Transform3D(Basis.from_scale(sc), Vector3(0, TOP * (1.0 - sc.y), 0))


func _lose_foot(vel: Vector3) -> void:
	var b := _loose(foot, "schirmfuss", B.PARASOL_MASS["foot"], FOOT, Vector3(0, 0.05, 0))
	foot = null
	_foot_shape.queue_free()
	b.linear_velocity = vel * 0.22
	b.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-3, 3), randf_range(-1, 1))
	broke.emit(b)


func _lose_roof(vel: Vector3) -> void:
	fold = 0.55
	_pose()
	var at := roof.transform
	var b := _loose(roof, "schirmdach", B.PARASOL_MASS["roof"], Vector3(0.9, 1.0, 0.9), at * Vector3(0, 2.4, 0))
	roof = null
	b.linear_damp = 0.5                               # Stoff segelt
	b.angular_damp = 1.2
	b.linear_velocity = vel * 0.55 + Vector3(randf_range(-1, 1), 3.2, randf_range(-1, 1))
	b.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
	broke.emit(b)


## Ein Teil als eigener Körper dort, wo es gerade ist.
func _loose(mi: MeshInstance3D, what: String, kg: float, size: Vector3, at: Vector3) -> PhysProps.PropBody:
	var b := PhysProps.PropBody.new()
	b.kind = what
	b.name = what
	b.mass = kg
	b.com = at
	b.height = size.y
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = at
	b.collision_layer = PhysProps.LAYER
	b.collision_mask = 1 | PhysProps.LAYER
	b.contact_monitor = true
	b.max_contacts_reported = 2
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = at
	b.add_child(cs)
	remove_child(mi)
	b.add_child(mi)
	b.add_to_group("physprops")
	b.set_meta("hit_at", Engine.get_physics_frames())
	get_parent().add_child(b)
	b.global_transform = global_transform
	b.add_collision_exception_with(self)
	return b


## Ein Fahrzeug ist darüber: Was noch offen war, liegt jetzt zusammengeklappt darunter (`RunOver._under` drückt den Stoff danach platt).
func crush() -> void:
	falling = true
	stage = maxi(stage, 1)
	if open:
		fold = 1.0
	if foot != null:                                  # Beton lässt sich nicht platt fahren: Er bricht ab und liegt daneben
		_lose_foot(linear_velocity)
		_weigh()
	_pose()
	_outline()


## Der liegende Mast für die Räder, die darüberrollen. Leer, solange er steht.
func ridge() -> Array:
	return [] if global_basis.y.y > 0.6 else [global_transform * Vector3(0, 0.2, 0), global_transform * Vector3(0, 2.6, 0)]


## Der Fuß ist zu schwer, um beim Vorbeigehen zu kippen; was man sieht, ist der Mast, der federt.
func _swing(delta: float) -> void:
	var dv := linear_velocity - _last_v
	_last_v = linear_velocity
	if stage > 0 or falling:
		if _sway != Vector2.ZERO:
			_sway = Vector2.ZERO
			_sway_v = Vector2.ZERO
			_pose()
		return
	var slide := Vector3(linear_velocity.x, 0, linear_velocity.z)
	if slide.length() > float(B.PARASOL_STAGES[1][1]):
		_shoved = true
		struck(slide, slide.length(), global_position)      # von etwas anderem geschoben (Tisch vor der Stoßstange, Tonne): auch dann fällt er
		return
	if dv.length() > 0.08:
		_sway_v += Vector2(dv.z, -dv.x) * float(SWAY["take"])
	if _sway.length() < 0.0004 and _sway_v.length() < 0.004:
		return
	_sway_v += (-_sway * float(SWAY["k"]) - _sway_v * float(SWAY["damp"])) * delta
	_sway = (_sway + _sway_v * delta).limit_length(SWAY["max"])
	if _sway.length() < 0.0006 and _sway_v.length() < 0.006:
		_sway = Vector2.ZERO
		_sway_v = Vector2.ZERO
	_pose()


func _physics_process(delta: float) -> void:
	_swing(delta)
	if _tip > 0.0:
		_tip -= delta
		var slide := Vector3(linear_velocity.x, 0, linear_velocity.z)
		var s := stage_of(slide.length()) if _shoved else 0
		if s > stage:
			_break(s, slide.normalized(), slide)
		if global_basis.y.y < 0.55:
			_tip = 0.0
		elif angular_velocity.dot(_tip_spin.normalized()) < _tip_spin.length():      # der schwere Fuß und der Tisch dahinter richten ihn sonst wieder auf
			angular_velocity = _tip_spin
	if sleeping and fold in [0.0, 1.0]:
		return
	if not falling and global_basis.y.y < TIPPED:
		falling = true
		stage = maxi(stage, 1)
		_outline()
	if falling and open and roof != null and fold < 1.0:
		fold = minf(fold + delta * _rush / B.PARASOL_FOLD_TIME, 1.0)
		if not has_meta("flat"):
			_pose()
		if fold >= 0.5 and _roof_shape == null:
			_cloth()
		if fold >= 1.0:
			_outline()
	elif falling and not open and _roof_shape == null and roof != null:
		_cloth()


## Erst am Boden braucht der Stoff eine Form: Zusammengeklappt liegt er als Rolle auf dem Pflaster.
func _cloth() -> void:
	var c := CapsuleShape3D.new()
	c.radius = 0.13
	c.height = 1.4
	_roof_shape = _shape(c, Vector3.ZERO)
	_roof_shape.transform = _above() * Transform3D(Basis.IDENTITY, Vector3(0, 2.05 if open else 1.6, 0))
