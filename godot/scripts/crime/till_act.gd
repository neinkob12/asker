class_name TillAct
extends HoldupAct
## Der überfallene Verkäufer (docs/ueberfaelle.md, „Kasse leeren“): in Panik. Er hastet an die Kasse, haut daneben und noch einmal auf die
## Taste, rafft mit beiden Händen alle Scheine auf einmal heraus, wirft sie dir als wirren Haufen auf die Theke, schiebt ihn hin und weicht
## mit den Händen vor dem Gesicht zurück. Er will es nur hinter sich haben. `Robbery` gibt den Takt (`pace`), Warnschüsse und Abbruch; Lade
## und Geld hängen am Raum. Ohne Kasse (Prüfungen, fremde Läden) bleibt es bei der Angst.

enum Step { SHOCK, WALK, PLACE, TILL, DONE }

const STAND := 0.68                                  # m hinter der Mitte der Kasse
const WALK_SPEED := 1.7
const WALK_MAX := 9.0
const SIDE_MAX := 1.9
const BRAKE := 0.50                                  # so weit vor dem Platz hält er an, den Rest machen kleine Schritte
const HASTE := 1.05                                  # m/s: hastige Seitschritte hinter der Theke
const FREEZE := 0.8                                  # s: "stubborn" ist erst starr vor Schreck
const BACK_OFF := 0.16                               # m: so weit weicht er danach zurück
const FEAR := {"timid": 1.0, "calm": 0.8, "stubborn": 0.9, "alarm": 0.85}
const SPEED := {"timid": 1.06, "calm": 1.0, "stubborn": 0.98, "alarm": 1.02}

signal placed(count: int, total: int)                # der Haufen liegt auf der Theke
signal opened
signal knob                                          # hat unter der Theke gedrückt
signal finished

var temper := "calm"                                 # timid, calm, stubborn, alarm
var now := Step.SHOCK
var bundles := 16                                    # Scheine
var laid := 0
var pressed := false                                 # stubborn: hat sich gefangen
var drawer: TillDrawer
var pile: CashHeap                                   # das Geld auf der Theke (Kinder: Scheine)
var till := Transform3D.IDENTITY                     # Kasse in der Welt, −Z = Bedienseite
var fallen: Array = []                               # Scheine, die ihm aus den Händen gefallen sind (RigidBody3D)
var pad := Vector3.ZERO                              # Mitte der Ablage, Oberkante der Platte (Raum der Kasse)
var pad_half := Vector2(0.15, 0.08)
var stand := Vector3.ZERO
var stand_yaw := 0.0
var path := PackedVector3Array()
var walked := 0.0
var has_till := false
var jumped := false                                  # musste an die Kasse gesetzt werden (Weg versperrt)
var grabs: Array = []                                # so weit lagen die Hände beim Zugreifen und Ablegen daneben, in m (Prüfung)
var _take := "R"
var _other := "L"
var _stall := 0.0
var _blocked := 0.0
var _braking := false
var _boost := 0.0
var _back := 0.0
var _seed := 0
var _length := 1.0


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
	bundles = clampi(count, 1, 26)
	pressed = temper != "stubborn"
	_boost = 0.0
	if not spot.is_empty() and room != null:
		has_till = true
		_aim_till(spot, room)
		drawer = TillDrawer.create(String(spot["kind"]))
		room.add_child(drawer)
		drawer.global_transform = till
		pile = CashHeap.new()
		pile.name = "Geld"
		room.add_child(pile)
		pile.global_transform = till * Transform3D(Basis.IDENTITY, pad)
		pile.fill(bundles, _seed, drawer.tray, TillDrawer.slot, pad_half)
		_plan_path(room, grid)
	_shock()


func _aim_till(spot: Dictionary, room: Node3D) -> void:
	var turn := Basis(Vector3.UP, float(spot.get("yaw", 0.0)))      # Auftrag 67: Theken stehen auch quer im Raum
	till = (room.global_transform * Transform3D(turn, spot["at"] as Vector3)).orthonormalized()
	var best: Array = (spot["pads"] as Array)[0]
	pad = turn.inverse() * ((best[0] as Vector3) - (spot["at"] as Vector3))
	pad_half = best[1]
	stand_yaw = atan2(till.basis.z.x, till.basis.z.z)
	if spot.has("stand"):
		var s := turn.inverse() * ((spot["stand"] as Vector3) - (spot["at"] as Vector3))
		stand = till * s
		stand_yaw += clampf(atan2(-s.x, 0.6), -0.55, 0.55)
	else:
		stand = till * Vector3(clampf(pad.x * 0.55, -0.22, 0.22), 0.0, -STAND)
		stand = _free_stand(stand)
	stand.y = ped.global_position.y
	# Die Hand auf der Seite des Geldes greift; die linke Seite des Verkäufers liegt bei +X der Kasse
	_take = "L" if pad.x > 0.0 else "R"
	if spot.has("stand"):
		_take = "L" if (turn.inverse() * ((spot["at"] as Vector3) - (spot["stand"] as Vector3))).x > 0.0 else "R"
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
	cower("R", 0.15)
	cower("L", 0.15)
	beat(0.38, func() -> void: jerk = 0.7)
	beat(0.0, func() -> void: now = Step.WALK if has_till else Step.DONE)


## Warnschuss: zuckt zusammen, gibt nach, wird schneller.
func warn_shot() -> void:
	jerk = 1.0
	crouch = maxf(crouch, 0.25)
	fear = 1.0
	pressed = true
	_boost = minf(_boost + 0.6, 0.7)


## Taktgeber des Überfalls: 1 = normal, 0 = erstarrt (der Spieler schaut weg).
func set_rate(rate: float) -> void:
	pace = clampf(rate * float(SPEED[temper]) * (1.0 + _boost), 0.0, 1.9)


## 0..1: wie weit die Kasse geleert ist.
func progress() -> float:
	if now < Step.TILL:
		return 0.0
	var rest := maxf(_left, 0.0)
	for b: Array in _beats:
		rest += float(b[0])
	return clampf(1.0 - rest / _length, 0.0, 1.0)


func drive(delta: float) -> void:
	var dt := delta * pace
	match now:
		Step.WALK:
			walked += delta
			_run_beats(dt)
			if not pressed:                                  # sturer Kopf: bleibt erst einmal stehen und schaut dich an
				_stall += dt
				if _stall > FREEZE:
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
			var there := _shuffle(stand, stand_yaw, delta, HASTE * maxf(pace, 0.5))
			if not there and Vector2(ped.velocity.x, ped.velocity.z).length() < 0.05:
				_blocked += delta                        # kommt nicht näher heran: von hier aus greifen
			if (there and absf(wrapf(stand_yaw - ped.look_yaw, -PI, PI)) < 0.12) or walked > WALK_MAX or _blocked > 0.5:
				_arrive()
		Step.TILL:
			_run_beats(dt)
			_shuffle(stand, stand_yaw, delta, 0.3)
		_:
			_run_beats(dt)
			var yaw := ped.yaw_to(ped.threat_from) if not has_till else stand_yaw + clampf(wrapf(ped.yaw_to(ped.threat_from) - stand_yaw, -PI, PI), -0.6, 0.6)
			if now == Step.DONE:
				_back += delta
			if has_till and _back > 0.0 and _back < 0.6:                     # weg von der Theke
				_shuffle(stand - till.basis.z * BACK_OFF, yaw, delta, 0.5)
			else:
				_stand(delta, yaw)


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
			_shuffle(path[0], stand_yaw, delta, HASTE * maxf(pace, 0.6))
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
	panic().amount_want = 0.35                               # die Arbeit zwingt ihn über die Kasse, das Zittern bleibt
	var sd := _side()
	var key := Vector3(sd * 0.05, 0.075, TillDrawer.FRONT - 0.006)
	beat(0.20, func() -> void:                                # haut daneben …
		nod_want = 0.32
		reach(_take, _at_till(key + Vector3(sd * 0.045, 0.030, -0.012), Vector3(0, -0.45, 1), Vector3(0, -1, 0.0), "point", "tip"), 0.19)
		if temper != "alarm":
			reach(_other, _over(_other, 0.17, 0.27), 0.22)
		else:                                                    # eine Hand verschwindet kurz unter der Theke
			reach(_other, _at_till(Vector3(-signf(sd) * 0.36 + _stand_x(), -0.20, -0.42), Vector3(0, -0.1, 1), Vector3(0, 1, 0), "point", "palm"), 0.30))
	beat(0.10, func() -> void: reach(_take, _at_till(key + Vector3(sd * 0.02, 0.03, -0.07), Vector3(0, -0.45, 1), Vector3(0, -1, 0.0), "point", "tip"), 0.09))
	beat(0.12, func() -> void: reach(_take, _at_till(key, Vector3(0, -0.45, 1), Vector3(0, -1, 0.0), "point", "tip"), 0.11))
	if temper == "alarm":
		beat(0.03, func() -> void: knob.emit())
	beat(0.17, func() -> void:                                # … und noch einmal: Sie springt auf, beide Hände hinein
		drawer.open()
		opened.emit()
		reach(_take, _over(_take, 0.17, 0.27), 0.16)
		reach(_other, _over(_other, 0.17, 0.27), 0.20))
	beat(0.24, func() -> void: _both(0.150, 0.112, 0.22))
	beat(0.20, func() -> void: _both(0.068, 0.108, 0.19))     # alles zusammenscharren
	beat(0.09, func() -> void: _both(0.082, 0.112, 0.08))
	beat(0.13, func() -> void:
		_grab_all()
		_both(GRIP, 0.112, 0.12))
	beat(0.30, func() -> void:                                # in einem Zug hinüber
		reach(_take, _drop_at(_take, 0.0), 0.29, 0.07)
		reach(_other, _drop_at(_other, 0.0), 0.29, 0.07))
	beat(0.11, func() -> void:
		_dump()
		reach(_take, _drop_at(_take, 0.05), 0.10)
		reach(_other, _drop_at(_other, 0.05), 0.10))
	beat(0.16, func() -> void:                                # schiebt ihn dir hin
		nod_want = 0.0
		reach(_take, _shove(), 0.15)
		cower(_other, 0.26))
	beat(0.30, func() -> void:
		cower(_take, 0.28)
		panic().amount_want = 1.0
		panic().flinch()
		finished.emit())
	beat(0.0, func() -> void:
		now = Step.DONE
		done = true)
	_length = 0.0
	for b: Array in _beats:
		_length += float(b[0])


func _side() -> float:
	return 1.0 if _take == "L" else -1.0


func _stand_x() -> float:
	return (till.affine_inverse() * stand).x


# --- Beide Hände am Geld ---------------------------------------------------------------------------------------------------------------

const GRIP := 0.058                                  # halber Abstand der Handflächen am Knäuel
const DROP := 0.125                                  # so hoch über der Platte lassen die Hände los
const HEART := Vector3(0, -0.022, 0.03)              # Mitte des Knäuels, von der Mitte zwischen den Handflächen aus


## Hand `s` seitlich an etwas: `at` = Mitte (Raum der Kasse), `wide` = halber Abstand der Hände. Finger nach vorn unten, Flächen zueinander.
func _beside(s: String, at: Vector3, wide: float) -> Dictionary:
	var g := _sg(s)
	return {"space": "world", "at": till * (at + Vector3(g * wide, 0, 0)), "y": till.basis * Vector3(-g * 0.12, -0.55, 0.80), "palm": till.basis * Vector3(-g, -0.25, 0.05),
			"ref": "palm", "grip": "claw", "shake": 0.7}


func _over(s: String, wide: float, high: float) -> Dictionary:
	return _beside(s, Vector3(clampf(_stand_x() * 0.4, -0.16, 0.16), high, _tray_z()), wide)      # seitlich zur Kasse: näher bei sich


func _tray_z() -> float:
	return TillDrawer.FRONT + 0.075 - TillDrawer.OUT


func _both(wide: float, high: float, time: float) -> void:
	for s: String in SIDES:
		reach(s, _over(s, wide, high), time)


## Hier lässt er los: über der Ablage, ein Stück näher bei sich.
func _drop_at(s: String, open: float) -> Dictionary:
	return _beside(s, pad + Vector3(0, DROP, -0.05 - clampf(0.98 - ped.model.scale.y, 0.0, 0.15) * 0.6), GRIP + open)


func _shove() -> Dictionary:
	return _at_till(pad + Vector3(_side() * 0.02, 0.060, -0.055), Vector3(-_side() * 0.25, 0.30, 0.9), Vector3(0, -0.75, 0.65), "soft", "palm")


func _palms() -> Vector3:
	var mid := Vector3.ZERO
	for s: String in SIDES:
		mid += hand_world(s) * (_offset(ped.skeleton, "palm", "claw", s) * ped.skeleton.global_transform.basis.get_scale().x) * 0.5
	return mid


func _knot() -> Transform3D:
	return Transform3D(till.basis, _palms() + till.basis * HEART)


## Wie weit die Hände neben ihrem Ziel sind (Prüfung).
func _note_miss() -> void:
	grabs.append(maxf(float(misses.get("L", 0.0)), float(misses.get("R", 0.0))))


func _grab_all() -> void:
	_note_miss()
	pile.clutch(_knot(), 0.13)


func _dump() -> void:
	_note_miss()
	var space := ped.get_world_3d().direct_space_state
	var ground := ped.global_position.y
	pile.lose(2 if bundles > 8 else 0, drawer, func(at: Vector3) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.02, 0), at + Vector3(0, -2.0, 0), 1))
		return (hit["position"] as Vector3).y if not hit.is_empty() else ground)
	pile.spill()
	laid = bundles
	placed.emit(laid, bundles)


func _at_till(at: Vector3, y: Vector3, palm: Vector3, grip: String, ref: String) -> Dictionary:
	return {"space": "world", "at": till * at, "y": till.basis * y, "palm": till.basis * palm, "ref": ref, "grip": grip, "shake": 0.5}


func _props(_sk: Skeleton3D) -> void:
	if is_instance_valid(pile) and pile.held:
		pile.frame = _knot()


## Mitten im Griff ist Schluss: Was er in den Händen hat, fällt herunter.
func cancel() -> void:
	if not on:
		return
	super()
	panic().amount_want = 1.0
	if is_instance_valid(pile) and pile.held and pile.is_inside_tree():
		pile.held = false
		for n: MeshInstance3D in pile.notes:
			n.reparent(pile.get_parent())
			fallen.append(HoldupAct.let_fall(n, Vector3(CashHeap.SIZE.x, 0.01, CashHeap.SIZE.y), Vector3(randf_range(-0.5, 0.5), 0.5, randf_range(-0.5, 0.5)), CrimeBalance.TILL_PILE_LIFETIME))
		pile.notes.clear()
