class_name KnifeWork
extends Node
## Messer (Auftrag 66, docs/waffen.md „Messer“): Nah an jemandem sticht die linke Maustaste in die Stelle, auf die der Spieler schaut; die
## rechte hebt das Messer zum Wurf und zeigt die Flugbahn, die linke wirft es dann. Wer nichts vor sich hat, schneidet wie bisher.
## Gehört zur `Armory` und nutzt ihre Wege für Schaden, Blutung, Blut, Zeugen und Fahndung. Das Bild der Hand macht `HandStab`,
## das fliegende und steckende Messer `ThrownKnife`.

var armory: Armory
var stabbing := false                 # ein Stich läuft und hat noch nicht getroffen
var stabs := 0                        # Zähler für Prüfskripte
var throws := 0
var last := {}                        # Ergebnis des letzten Stichs
var last_thrown: ThrownKnife = null
var test_aim := false                 # Prüfhaken: gilt als „rechte Maustaste gehalten“
var _ped_id := 0
var _hook: BoneAttachment3D            # hängt am Knochen der Stelle, folgt jeder Bewegung
var _spot := Vector3.ZERO              # die Stelle im Raum dieses Knochens
var _world := Vector3.ZERO
var _lunge := Vector3.ZERO
var _lunge_left := 0.0
var _arc: ThrowArc
var _leaving := false                  # geworfen, die leere Hand schwingt noch aus


func setup(a: Armory) -> void:
	armory = a
	armory.hands.stab.released.connect(_on_released)


func reset() -> void:
	cancel()
	for k in _knives():
		k.queue_free()


func cancel() -> void:
	stabbing = false
	_leaving = false
	_lunge_left = 0.0
	_drop_hook()
	if _arc != null:
		_arc.hide_path()
	if armory != null and armory.hands != null:
		armory.hands.stab.cancel()


func _drop_hook() -> void:
	if _hook != null and is_instance_valid(_hook):
		_hook.queue_free()
	_hook = null


# ------------------------------------------------------------------------------------------------------ Stich

## Wen und wo trifft ein Stich jetzt? {ped, pos (Haut), bone, part} oder leer.
func stab_target() -> Dictionary:
	var pl := armory.player
	var from := pl.camera.global_position
	var fwd := -pl.camera.global_transform.basis.z
	var m: Dictionary = WeaponDefs.get_def(WeaponDefs.KNIFE)["melee"]
	var tgt := Shot.melee_target(get_tree(), pl.get_world_3d().direct_space_state, from, fwd, KnifeBalance.REACH, float(m["arc_deg"]), [pl.get_rid()])
	if String(tgt["kind"]) != "ped":
		return {}
	var ped: Pedestrian = tgt["ped"]
	# genau unter dem Fadenkreuz, sonst knapp daneben, sonst die nächste Stelle des Körpers zum Blick
	var hit := BodyHit.of_ped(ped, from, from + fwd * (KnifeBalance.REACH + Shot.LYING_REACH))
	if hit.is_empty():
		hit = BodyHit.of_ped(ped, from, from + fwd * (KnifeBalance.REACH + Shot.LYING_REACH), KnifeBalance.GROW)
	if hit.is_empty():
		hit = BodyHit.of_ped(ped, from, from + ((tgt["pos"] as Vector3) - from).normalized() * (KnifeBalance.REACH + 0.6), 0.03)
	var at: Vector3 = hit.get("position", tgt["pos"])
	var site := ped.part_at(at)
	if site.is_empty():
		return {}
	return {"ped": ped, "bone": site["bone"], "part": site["part"], "lpos": site["lpos"], "pos": at}


## Beginnt den Stich, wenn jemand nah genug ist. Sonst `false`, dann schneidet die `Armory` wie bisher.
func begin_stab() -> bool:
	if not KnifeBalance.STAB_ENABLED or not armory.hands.stab.can_stab():
		return false
	var tgt := stab_target()
	if tgt.is_empty():
		return false
	var ped: Pedestrian = tgt["ped"]
	_ped_id = ped.get_instance_id()
	_drop_hook()
	_hook = BoneAttachment3D.new()
	_hook.name = "Einstich"
	_hook.bone_name = tgt["bone"]
	ped.skeleton.add_child(_hook)
	_spot = tgt["lpos"]
	_world = tgt["pos"]
	stabbing = true
	stabs += 1
	armory.hands.stab.stab(spot_world, float(KnifeBalance.DEPTH.get(tgt["part"], 0.1)))
	if armory.audio != null:
		armory.audio.swing("knife", armory.player.camera.global_position)
	# Der Körper geht mit: Ist die Stelle weiter weg, als der Arm reicht, macht der Spieler einen Schritt hinein
	var pl := armory.player
	var to := _world - pl.camera.global_position
	var need := to.length() - KnifeBalance.ARM
	_lunge_left = 0.0
	if absf(need) > 0.02 and pl.is_on_floor():        # zu nah: etwas Platz nehmen, sonst knickt das Handgelenk
		_lunge = Vector3(to.x, 0.0, to.z).normalized() * clampf(need, -KnifeBalance.MAKE_ROOM, KnifeBalance.LUNGE) / KnifeBalance.LUNGE_TIME
		_lunge_left = KnifeBalance.LUNGE_TIME
	return true


## Die Stelle am Körper in der Welt, jetzt.
func spot_world() -> Vector3:
	if _hook != null and is_instance_valid(_hook) and _hook.is_inside_tree():
		_world = _hook.global_transform * _spot
	return _world


## Trefferbild des Stichs: Schaden, Wunde und Blutung genau an der Stelle, in der die Klinge steckt.
func resolve_stab() -> Dictionary:
	var pl := armory.player
	var ped := instance_from_id(_ped_id) as Pedestrian
	var out := {"kind": "none", "pos": _world, "ped": null, "zone": "", "killed": false, "damage": 0.0, "power": 1.0, "weapon": WeaponDefs.KNIFE, "stunned": false, "bleeding": false, "quiet": false, "stab": true}
	last = out
	armory.swings_total += 1
	var eye := pl.camera.global_position
	if ped == null or not ped.is_inside_tree() or ped.is_protected():
		armory.hands.stab.miss()
		return out
	var pos := spot_world()
	if eye.distance_to(pos) > KnifeBalance.ARM + KnifeBalance.SLIP:
		armory.hands.stab.miss()                # rechtzeitig zurückgewichen
		return out
	var def := WeaponDefs.get_def(WeaponDefs.KNIFE)
	var m: Dictionary = def["melee"]
	var quiet := is_quiet(ped)
	var speed := Vector2(pl.velocity.x, pl.velocity.z).length()
	var power := KnifeBalance.BACK_POWER if quiet else KnifeBalance.POWER * (1.0 + float(m["speed_mult"]) * clampf(speed / Player.SPRINT_SPEED, 0.0, 1.0))
	if quiet:
		ped.cry_cd = maxf(ped.cry_cd, KnifeBalance.QUIET_CRY)
	out["quiet"] = quiet
	out["power"] = power
	var site := ped.part_at(pos)
	armory.hands.stab.landed(float(KnifeBalance.DEPTH.get(String(site.get("part", "chest")), 0.1)))
	armory._melee_ped(out, {"ped": ped, "pos": pos}, def, m, power, (pos - eye).normalized(), quiet)
	out["pos"] = pos
	if ped.state == Pedestrian.State.STAGGER:       # die Klinge hält ihn fest: Er sackt zusammen und fliegt nicht weg
		ped.stagger_vel = ped.stagger_vel.limit_length(KnifeBalance.PUSH)
		ped.velocity = ped.velocity.limit_length(KnifeBalance.PUSH)
	armory.swung.emit(out)
	return out


## Blut eines Stichs: ein kleiner Schwall an der Klinge, Tropfen vor die Füße (die Stufe und „aus“ prüft `Gore`).
func bleed(ped: Pedestrian, pos: Vector3, normal: Vector3, killed: bool) -> void:
	var gore := armory.gore
	gore.spurt(pos, normal * 0.5 + Vector3(0, -0.35, 0), KnifeBalance.BLOOD)
	gore.stain_at(Vector3(pos.x, ped.global_position.y + 0.02, pos.z) + normal * 0.25, 0.4)
	if killed:
		var pid := ped.get_instance_id()
		get_tree().create_timer(1.3).timeout.connect(func() -> void:
			var body := instance_from_id(pid) as Node3D
			if body != null and is_instance_valid(gore) and gore.is_inside_tree():
				gore.stain_at(body.global_position, CrimeBalance.BODY_BLOOD_SIZE))


## Ahnt das Opfer nichts, und steht der Spieler in seinem Rücken?
func is_quiet(ped: Pedestrian) -> bool:
	if ped.dead or not (ped.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND, Pedestrian.State.SIT, Pedestrian.State.ORDER]):
		return false
	return ActionRules.is_behind(ped.look_yaw, armory.player.global_position - ped.global_position, KnifeBalance.BACK_ANGLE)


## Leiser Stich: Es erschrickt nur, wer nah ist und es sieht.
func scare_quiet(victim: Pedestrian, from: Vector3) -> void:
	var space := victim.get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p := n as Pedestrian
		if p == null or p == victim or p.dead or p.global_position.distance_to(from) > KnifeBalance.QUIET_RADIUS:
			continue
		var to := victim.global_position - p.global_position
		to.y = 0.0
		if rad_to_deg(Vector3(sin(p.look_yaw), 0.0, cos(p.look_yaw)).angle_to(to)) > KnifeBalance.QUIET_FOV * 0.5:
			continue
		var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3(0, 1.6, 0), victim.global_position + Vector3(0, 1.1, 0), 1)
		if space.intersect_ray(q).is_empty():
			p.panic(from)


# ------------------------------------------------------------------------------------------------------ Wurf

func aiming() -> bool:
	return armory.current == WeaponDefs.KNIFE and (armory.player.aiming or test_aim) and KnifeBalance.THROW_ENABLED


## Eingabe mit dem Messer in der Hand; `true` = das Messer hat die Taste genommen.
func input(captured: bool) -> bool:
	if armory.current != WeaponDefs.KNIFE:
		return false
	if _leaving:
		return true
	if captured and aiming():
		if Input.is_action_just_pressed("attack"):
			throw_now()
		return true
	return false


func throw_now() -> bool:
	if not KnifeBalance.THROW_ENABLED or armory.current != WeaponDefs.KNIFE or armory.cooldown > 0.0 or _leaving or stabbing or armory.hands.stab.raise < 0.55:
		return false
	if not armory.hands.stab.throw_away():
		return false
	_leaving = true
	armory.cooldown = 0.45
	Sfx.play("whoosh", -5.0)
	return true


## Abflug: {from, vel, time (bis zum Ziel)}. Gezielt wird so, dass die Bahn durch das geht, was unter dem Fadenkreuz liegt.
func launch() -> Dictionary:
	var pl := armory.player
	var eye := pl.camera.global_position
	var b := pl.camera.global_transform.basis
	var space := pl.get_world_3d().direct_space_state
	var from := eye - b.z * 0.62 + b.x * 0.15
	var q := PhysicsRayQueryParameters3D.create(eye, from, 1 | 4)
	q.exclude = [pl.get_rid()]
	if not space.intersect_ray(q).is_empty():
		from = eye - b.z * 0.1                   # dicht vor einer Wand
	var hit := Shot.cast(space, eye, -b.z, KnifeBalance.AIM_MAX, [pl.get_rid()])
	var at: Vector3 = hit["position"] if not hit.is_empty() else eye - b.z * KnifeBalance.AIM_FAR
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var time := maxf(from.distance_to(at), 0.3) / KnifeBalance.SPEED
	return {"from": from, "vel": (at - from) / time + Vector3(0, 0.5 * g * time, 0), "time": time, "at": at}


## Bild des Loslassens: Das Messer verlässt die Hand dort, wo es gerade zu sehen ist.
func _on_released() -> void:
	if armory.current != WeaponDefs.KNIFE:
		return
	var l := launch()
	var node := armory.hands.weapon_node
	var up := deg_to_rad(60.0)
	if node != null and node.is_inside_tree():
		up = acos(clampf(node.global_basis.y.normalized().dot((l["vel"] as Vector3).normalized()), -1.0, 1.0))
	last_thrown = spawn()
	last_thrown.launch(l["from"], l["vel"], l["time"], up)
	throws += 1
	armory.lose(WeaponDefs.KNIFE)
	Events.send("thrown", {"kind": "knife", "speed": KnifeBalance.SPEED, "mass": 0.25})


func spawn() -> ThrownKnife:
	var all := _knives()
	if all.size() >= KnifeBalance.MAX_KNIVES:
		all[0].queue_free()
	var k := ThrownKnife.make(armory)
	armory.game.add_child(k)
	return k


func _knives() -> Array:
	return get_tree().get_nodes_in_group("thrown_knives").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()) if is_inside_tree() else []


# ------------------------------------------------------------------------------------------------------ Takt

func _physics_process(delta: float) -> void:
	if armory == null or armory.player == null or not is_instance_valid(armory.player):
		return
	var st := armory.hands.stab
	if _lunge_left > 0.0:
		armory.player.move_and_collide(_lunge * minf(delta, _lunge_left))
		_lunge_left -= delta
	if _hook != null and st.t < 0.0 and not stabbing:
		_drop_hook()
	if _leaving and st.throw_t < 0.0:
		_leaving = false
		if armory.current == WeaponDefs.KNIFE and not armory.has_weapon(WeaponDefs.KNIFE):
			armory.holster()
	var aim := aiming() and not _leaving and not stabbing and armory.player.can_act()
	st.want_raise = aim
	if aim and st.raise > 0.5:
		if _arc == null:
			_arc = ThrowArc.new()
			_arc.name = "MesserBahn"
			armory.game.add_child(_arc)
		var l := launch()
		_arc.show_path(l["from"], l["vel"], armory.player.get_world_3d().direct_space_state, [armory.player.get_rid()])
	elif _arc != null and _arc.visible:
		_arc.hide_path()


# ------------------------------------------------------------------------------------------------------ Spielstand

func save() -> Array:
	var out: Array = []
	for k: ThrownKnife in _knives():
		var p := k.ground_spot()
		out.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)])
	return out


func load_data(d: Variant) -> void:
	for k in _knives():
		k.queue_free()
	if not d is Array:
		return
	for e in (d as Array).slice(0, KnifeBalance.MAX_KNIVES):
		if e is Array and (e as Array).size() == 3:
			var p := Vector3(float(e[0]), float(e[1]), float(e[2]))
			if p.is_finite():
				spawn().lie(p)
