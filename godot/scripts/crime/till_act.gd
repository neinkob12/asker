class_name TillAct
extends HoldupAct
## Der überfallene Verkäufer (docs/ueberfaelle.md, „Kasse leeren“): erschrickt, geht mit erhobenen Händen an die Kasse, drückt sie auf,
## greift mehrmals hinein, legt Bündel für Bündel auf die Theke und nimmt die Hände wieder hoch. `Robbery` gibt den Takt (`pace`), Warnschüsse
## und Abbruch; Lade und Geld hängen am Raum. Ohne Kasse (Prüfungen, fremde Läden) bleibt es bei Schreck und erhobenen Händen.

enum Step { SHOCK, WALK, PLACE, TILL, DONE }

const NOTE := Vector3(0.070, 0.012, 0.126)           # ein Bündel, liegend
const STAND := 0.68                                  # m hinter der Mitte der Kasse
const WALK_SPEED := 1.4
const WALK_MAX := 9.0
const SIDE_MAX := 1.9
const BRAKE := 0.50                                  # so weit vor dem Platz hält er an, den Rest machen kleine Schritte
const FEAR := {"timid": 1.0, "calm": 0.45, "stubborn": 0.35, "alarm": 0.6}
const SPEED := {"timid": 1.06, "calm": 1.0, "stubborn": 0.98, "alarm": 1.02}

signal placed(count: int, total: int)
signal opened
signal knob                                          # hat unter der Theke gedrückt
signal finished

var temper := "calm"                                 # timid, calm, stubborn, alarm
var now := Step.SHOCK
var bundles := 4
var laid := 0
var pressed := false                                 # stubborn: hat nachgegeben
var drawer: TillDrawer
var pile: Node3D                                     # das Geld auf der Theke (Kinder: Bündel)
var till := Transform3D.IDENTITY                     # Kasse in der Welt, −Z = Bedienseite
var pad := Vector3.ZERO                              # Mitte der Ablage, Oberkante der Platte (Raum der Kasse)
var pad_half := Vector2(0.15, 0.08)
var stand := Vector3.ZERO
var stand_yaw := 0.0
var path := PackedVector3Array()
var walked := 0.0
var has_till := false
var jumped := false                                  # musste an die Kasse gesetzt werden (Weg versperrt)
var grabs: Array = []                                # Abstand Hand–Bündel beim Zugreifen und Ablegen in m (Prüfung)
var _take := "R"
var _other := "L"
var _held: Node3D = null
var _rel := Transform3D.IDENTITY
var _easing: Array = []                              # [Bündel, von, bis, t]
var _stall := 0.0
var _blocked := 0.0
var _braking := false
var _boost := 0.0
var _seed := 0


## Fester Charakter dieser Person.
static func temper_of(seed_value: int) -> String:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|kasse_charakter" % seed_value)
	var u := r.randf()
	return "timid" if u < 0.42 else ("calm" if u < 0.74 else ("stubborn" if u < 0.88 else "alarm"))


## `spot`: Angaben aus `TillSpot` (Meta `till` am Verkäufer), `room`: Raumknoten. `grid`: Wegenetz des Raums oder null.
func begin(p: Pedestrian, spot: Dictionary, room: Node3D, grid: ShopGrid, count: int) -> void:
	hire(self, p)
	p.provoked.connect(func(_from: Vector3) -> void: warn_shot())       # ein Schlag treibt ihn an wie ein Warnschuss
	_seed = int(p.rng.seed)
	temper = temper_of(_seed)
	fear = FEAR[temper]
	bundles = clampi(count, 1, 8)
	pressed = temper != "stubborn"
	_boost = 0.0
	if not spot.is_empty() and room != null:
		has_till = true
		_aim_till(spot, room)
		drawer = TillDrawer.create(String(spot["kind"]))
		room.add_child(drawer)
		drawer.global_transform = till
		pile = Node3D.new()
		pile.name = "Geld"
		room.add_child(pile)
		pile.global_transform = till * Transform3D(Basis.IDENTITY, pad)
		_plan_path(room, grid)
	_shock()


func _aim_till(spot: Dictionary, room: Node3D) -> void:
	till = (room.global_transform * Transform3D(Basis.IDENTITY, spot["at"] as Vector3)).orthonormalized()
	var best: Array = (spot["pads"] as Array)[0]
	pad = (best[0] as Vector3) - (spot["at"] as Vector3)
	pad_half = best[1]
	stand_yaw = atan2(till.basis.z.x, till.basis.z.z)
	if spot.has("stand"):
		var s := (spot["stand"] as Vector3) - (spot["at"] as Vector3)
		stand = till * s
		stand_yaw += clampf(atan2(-s.x, 0.6), -0.55, 0.55)
	else:
		stand = till * Vector3(clampf(pad.x * 0.55, -0.22, 0.22), 0.0, -STAND)
		stand = _free_stand(stand)
	stand.y = ped.global_position.y
	# Die Hand auf der Seite des Geldes greift; die linke Seite des Verkäufers liegt bei +X der Kasse
	_take = "L" if pad.x > 0.0 else "R"
	if spot.has("stand"):
		_take = "L" if (spot["at"] as Vector3).x > (spot["stand"] as Vector3).x else "R"
	_other = "R" if _take == "L" else "L"


## Steht hinter der Kasse etwas im Weg (Eimer, Kiste), dann ein Stück daneben.
func _free_stand(want: Vector3) -> Vector3:
	var space := ped.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CylinderShape3D.new()
	c.radius = 0.27
	c.height = 1.2
	q.shape = c
	q.collision_mask = 1
	var x0 := (till.affine_inverse() * want).x
	for off: float in [0.0, 0.08, 0.16, 0.24, 0.32, 0.40]:
		for s: float in [-signf(x0), signf(x0)]:
			var p := want + till.basis.x * off * s
			q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, ped.global_position.y + 0.85, p.z))
			if space.intersect_shape(q, 1).is_empty():
				return p
	return want


func _plan_path(room: Node3D, grid: ShopGrid) -> void:
	var d := stand - ped.global_position
	d.y = 0.0
	if d.length() < 0.7 or grid == null:
		path = PackedVector3Array([stand])
		return
	var inv := room.global_transform.affine_inverse()
	path = grid.path(ped.get_world_3d().direct_space_state, inv * ped.global_position, inv * stand, ped.global_position.y)
	if path.is_empty():
		path = PackedVector3Array([stand])


# --- Ablauf ----------------------------------------------------------------------------------------------------------------------

func _shock() -> void:
	now = Step.SHOCK
	beat(0.20, func() -> void:
		jerk = 1.0
		crouch_want = 0.22
		hands_up("R", 0.26)
		hands_up("L", 0.30))
	beat(0.42, func() -> void: crouch_want = 0.0)
	beat(0.0, func() -> void: now = Step.WALK if has_till else Step.DONE)


## Warnschuss: zuckt zusammen, gibt nach, wird schneller.
func warn_shot() -> void:
	jerk = 1.0
	crouch = maxf(crouch, 0.25)
	fear = 1.0
	pressed = true
	_boost = minf(_boost + 0.35, 0.5)


## Taktgeber des Überfalls: 1 = normal, 0 = erstarrt (der Spieler schaut weg).
func set_rate(rate: float) -> void:
	pace = clampf(rate * float(SPEED[temper]) * (1.0 + _boost), 0.0, 1.7)


func drive(delta: float) -> void:
	var dt := delta * pace
	match now:
		Step.WALK:
			walked += delta
			_run_beats(dt)
			if not pressed:                                  # sturer Kopf: bleibt erst einmal stehen und schaut dich an
				_stall += dt
				if _stall > 1.5:
					pressed = true
				_stand(delta, ped.yaw_to(ped.threat_from))
				return
			if pace < 0.35:
				_stand(delta, ped.yaw_to(ped.threat_from))
				return
			_go(delta)
		Step.PLACE:
			walked += delta
			_run_beats(dt)
			if pace < 0.35:
				_stand(delta, stand_yaw)
				return
			var there := _shuffle(stand, stand_yaw, delta, SIDE_STEP * maxf(pace, 0.5))
			if not there and Vector2(ped.velocity.x, ped.velocity.z).length() < 0.05:
				_blocked += delta                        # kommt nicht näher heran: von hier aus greifen
			if (there and absf(wrapf(stand_yaw - ped.look_yaw, -PI, PI)) < 0.12) or walked > WALK_MAX or _blocked > 0.5:
				_arrive()
		Step.TILL:
			_run_beats(dt)
			_shuffle(stand, stand_yaw, delta, 0.3)
		_:
			_run_beats(dt)
			_stand(delta, ped.yaw_to(ped.threat_from) if not has_till else stand_yaw + clampf(wrapf(ped.yaw_to(ped.threat_from) - stand_yaw, -PI, PI), -0.6, 0.6))


func _go(delta: float) -> void:
	var here := ped.global_position
	var far := Vector2(stand.x - here.x, stand.z - here.z).length()
	if _braking:
		if _brake(delta, far):
			now = Step.PLACE
		return
	while path.size() > 1 and Vector2(path[0].x - here.x, path[0].z - here.z).length() < 0.32:
		path.remove_at(0)
	# Kurze Wege hinter der Theke geht er mit hastigen Seitschritten und lässt dich nicht aus den Augen
	if far < SIDE_MAX and ped.speed_now < 0.2:
		if path.size() == 1 or far < 0.5:
			now = Step.PLACE
		else:
			_shuffle(path[0], stand_yaw, delta, SIDE_STEP * maxf(pace, 0.6))
	elif far < BRAKE or walked > WALK_MAX:
		_braking = true
	else:
		_walk(path[0], delta, WALK_SPEED * maxf(pace, 0.6))


func _arrive() -> void:
	var off := Vector2(stand.x - ped.global_position.x, stand.z - ped.global_position.z).length()
	if off > 0.35:                                           # eingeklemmt: lieber setzen, als neben der Kasse in die Luft greifen
		jumped = true
		ped.global_position = Vector3(stand.x, ped.global_position.y, stand.z)
	else:
		stand = Vector3(ped.global_position.x, stand.y, ped.global_position.z)
	now = Step.TILL
	_beats.clear()
	_left = 0.0
	for i in bundles:
		var b := HoldupAct.thing("geldhand", Vector3(NOTE.x, NOTE.z, NOTE.y), Color(0.36, 0.52, 0.34), drawer.tray)
		b.transform = TillDrawer.slot(i) * _flat()
	if temper == "alarm":
		beat(0.46, func() -> void:                           # die Hand verschwindet kurz unter der Theke
			reach(_other, _at_till(Vector3(-signf(_side()) * 0.36 + _stand_x(), -0.20, -0.42), Vector3(0, -0.1, 1), Vector3(0, 1, 0), "point", "palm"), 0.42))
		beat(0.16, func() -> void: knob.emit())
	beat(0.40, func() -> void:
		nod_want = 0.32
		reach(_take, _at_till(Vector3(signf(_side()) * 0.05, 0.075, TillDrawer.FRONT - 0.006), Vector3(0, -0.45, 1), Vector3(0, -1, 0.0), "point", "tip"), 0.38))
	beat(0.10)
	beat(0.24, func() -> void:
		drawer.open()
		opened.emit()
		reach(_take, _at_till(Vector3(signf(_side()) * 0.09, 0.20, -0.50), Vector3(0, -0.5, 1), Vector3(0, -1, -0.5), "soft", "palm"), 0.22)
		hands_up(_other, 0.5, 0.5))
	for i in range(bundles - 1, -1, -1):
		_bundle(i, bundles - 1 - i)
	beat(0.55, func() -> void:
		nod_want = 0.0
		hands_up(_take, 0.5)
		hands_up(_other, 0.4)
		finished.emit())
	beat(0.0, func() -> void:
		now = Step.DONE
		done = true
		crouch_want = 0.45 if temper != "calm" else 0.18)


func _side() -> float:
	return 1.0 if _take == "L" else -1.0


func _stand_x() -> float:
	return (till.affine_inverse() * stand).x


## Ein Bündel aus Fach `i` holen und als `n`-tes ablegen.
func _bundle(i: int, n: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|buendel|%d" % [_seed, i])
	var from := TillDrawer.slot(i)
	from.origin.z -= TillDrawer.OUT
	var to := _place(n, r)
	var note := drawer.tray.get_child(1 + i) as Node3D
	beat(0.33, func() -> void: reach(_take, _grab(from, 0.0), 0.32, 0.045))
	if (n == 0 or r.randf() < fear * 0.35) and n < 3:        # fahrig: greift daneben und noch einmal nach
		beat(0.13, func() -> void: reach(_take, _grab(from.translated(Vector3(0.012, 0.018, -0.016)), 0.0), 0.12))
		beat(0.13, func() -> void: reach(_take, _grab(from, 0.0), 0.12))
	beat(0.09, func() -> void: fingers(_take, "glass"))
	beat(0.38, func() -> void:
		_hold(note)
		reach(_take, _grab(to, 1.0), 0.37, 0.10))
	beat(0.06, func() -> void: _lay(note, to, n))


func _place(n: int, r: RandomNumberGenerator) -> Transform3D:
	var cols := 3 if pad_half.x > 0.12 else 2
	var x := (float(n % cols) - (cols - 1) * 0.5) * (0.088 if cols == 3 else 0.074)
	return Transform3D(Basis(Vector3.UP, r.randf_range(-0.16, 0.16)), pad + Vector3(x, NOTE.y * (0.5 + float(n / cols)), r.randf_range(-0.010, 0.010)))


## `geldhand` steht im Modell; so liegt es, lange Seite nach vorn.
static func _flat() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)


## Hand über einem liegenden Bündel (Lage im Raum der Kasse): Finger von oben an die lange Seite, Daumen gegenüber.
func _grab(note: Transform3D, _w: float) -> Dictionary:
	var g := till * note
	return {"space": "world", "at": g * Vector3(_side() * -0.018, 0.004, -0.018), "y": g.basis * Vector3(0, -0.72, 0.62), "palm": g.basis * Vector3(_side() * -0.25, -0.62, -0.72),
			"ref": "tips", "grip": "claw", "shake": 0.45}


func _at_till(at: Vector3, y: Vector3, palm: Vector3, grip: String, ref: String) -> Dictionary:
	return {"space": "world", "at": till * at, "y": till.basis * y, "palm": till.basis * palm, "ref": ref, "grip": grip, "shake": 0.5}


func _hold(note: Node3D) -> void:
	if not is_instance_valid(note):
		return
	grabs.append(_gap(note.global_transform))
	_rel = hand_world(_take).affine_inverse() * note.global_transform
	_held = note


func _gap(note: Transform3D) -> float:
	return tips_world(_take).distance_to(note * Vector3(_side() * -0.018, 0.018, 0.004))


func _lay(note: Node3D, to: Transform3D, n: int) -> void:
	_held = null
	fingers(_take, "claw")
	if not is_instance_valid(note) or not is_instance_valid(pile):
		return
	var goal := till * to * _flat()
	grabs.append(note.global_position.distance_to(goal.origin))
	note.reparent(pile)
	_easing.append([note, note.global_transform, goal, 0.0])
	laid = n + 1
	placed.emit(laid, bundles)


func _props(_sk: Skeleton3D) -> void:
	if is_instance_valid(_held):
		_held.global_transform = hand_world(_take) * _rel


func _process(delta: float) -> void:
	for e: Array in _easing:
		if is_instance_valid(e[0]):
			e[3] = minf(float(e[3]) + delta / 0.09, 1.0)
			(e[0] as Node3D).global_transform = (e[1] as Transform3D).interpolate_with(e[2], float(e[3]))
	_easing = _easing.filter(func(e: Array) -> bool: return float(e[3]) < 1.0)


func cancel() -> void:
	if not on:
		return
	super()
	for e: Array in _easing:
		if is_instance_valid(e[0]):
			(e[0] as Node3D).global_transform = e[2]
	_easing.clear()
	if is_instance_valid(_held) and _held.is_inside_tree():
		_held.reparent(_held.get_parent().get_parent().get_parent())       # aus der Lade in den Raum
		HoldupAct.let_fall(_held, Vector3(NOTE.x, NOTE.z, NOTE.y), Vector3(0, 0.4, 0))
	_held = null
