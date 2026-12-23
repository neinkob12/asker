class_name ActionDriveBy
extends Node
## Schießen aus dem Fahrzeug (Auftrag 55, `actions`): Im Auto (nicht auf Rad oder Roller) bleibt die Fernwaffe in der Hand
## (`Armory.car_ok_fn`). Q zieht und steckt weg (nur Pistole, Revolver, Maschinenpistole), R lädt nach, die linke Maustaste schießt
## aus dem Fenster auf der linken Seite des Wagens entlang der Kamerarichtung (Maschinenpistole: halten). Der Strahl geht von der
## Mündung zu dem Punkt, den die Kamera ansieht; die Streuung ist größer als zu Fuß und wächst mit dem Tempo. Nur Ton, Mündungsfeuer
## und Hülse sind zu sehen, keine Hand im Bild. Polizei und Zeugen reagieren wie bei jedem Schuss (`Armory` meldet `weapon_fired`
## und `crime`). Schrotflinte und Nahkampfwaffen gehen im Auto nicht.
## Das Waffen-Objekt kommt aus dem System `crime` (untypisiert, per `has_method`); fehlt es, tut dieses Teil nichts.

var sys: ActionsSystem
var armory: Variant = null
var shots := 0
var last_dir := Vector3.ZERO
var last_origin := Vector3.ZERO
var last_spread := 0.0
var rng := RandomNumberGenerator.new()
var test_fire := false            # Prüfhaken: gilt als „Maustaste gedrückt“
var _flash: MuzzleFx = null
var _flash_id := ""
var _flash_parent: Node = null


func setup(owner_sys: ActionsSystem, arms: Variant) -> void:
	sys = owner_sys
	armory = arms
	rng.seed = 4417
	if armory != null:
		armory.set("car_ok_fn", Callable(self, "car_ok"))


func in_car() -> bool:
	return String(sys.game.call("player_mode")) == "car" and sys.game.get("current_vehicle") != null


func weapon_ok(id: String) -> bool:
	return ActionsBalance.DRIVEBY_ALLOWED.has(id)


## Bleibt die Fernwaffe im Auto in der Hand? (Der Aufrufer ist `Armory`.)
func car_ok() -> bool:
	return sys.enabled and ActionsBalance.DRIVEBY_ENABLED and armory != null and in_car() and bool(armory.call("drawn")) and weapon_ok(String(armory.get("current")))


## Zeile unten in der Bildmitte im Auto: wie man aus dem Fenster schießt (leer, wenn es nicht passt).
func hint() -> String:
	if not ActionsBalance.DRIVEBY_ENABLED or armory == null or not in_car():
		return ""
	if car_ok():
		return "Fenster: Linke Maustaste schießt · R lädt nach · Q steckt weg"
	var owned: Dictionary = armory.get("owned")
	for id in ActionsBalance.DRIVEBY_ALLOWED:
		if owned.has(id):
			return "Q  Waffe ziehen (aus dem Fenster schießen)"
	return ""


func muzzle_world() -> Vector3:
	var v := sys.game.get("current_vehicle") as Node3D
	return v.to_global(ActionsBalance.DRIVEBY_ORIGIN) if v != null else sys.player.global_position


## Zielrichtung von der Mündung: dorthin, wohin die Kamera des Wagens schaut.
func aim_point() -> Vector3:
	var v: Variant = sys.game.get("current_vehicle")
	var cam: Camera3D = (v as Object).get("cam") if v != null else null
	if cam == null:
		return muzzle_world() - sys.player.global_transform.basis.z * 30.0
	var from := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from + fwd * 4.0, from + fwd * 120.0, 1 | 4 | 8)
	q.exclude = [(v as CollisionObject3D).get_rid()] if v is CollisionObject3D else []
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3) if not hit.is_empty() else from + fwd * 120.0


func spread_deg() -> float:
	var v: Variant = sys.game.get("current_vehicle")
	var speed := 0.0
	if v != null and (v as Object).has_method("forward_speed"):
		speed = absf(float((v as Object).call("forward_speed")))
	return minf(ActionsBalance.DRIVEBY_SPREAD + speed * ActionsBalance.DRIVEBY_SPEED_SPREAD, ActionsBalance.DRIVEBY_MAX_SPREAD)


## Ein Schuss aus dem Auto. Gibt das Ergebnis der Waffe zurück (leer, wenn nichts fiel).
func fire() -> Dictionary:
	if armory == null or not car_ok():
		return {}
	var origin := muzzle_world()
	var dir := (aim_point() - origin).normalized()
	last_spread = spread_deg()
	dir = _spread(dir, last_spread)
	# Die Waffe schießt von der Kamera des unsichtbaren Spielers: dorthin setzen, wo die Mündung ist
	sys.player.global_position = origin - Vector3(0, Player.EYE_HEIGHT, 0)
	var ammo_before := int(armory.call("mag"))
	var veh: Variant = sys.game.get("current_vehicle")
	armory.set("shot_exclude", [(veh as CollisionObject3D).get_rid()] if veh is CollisionObject3D else [])     # der Strahl geht durch das eigene Auto
	var res: Dictionary = armory.call("try_fire", dir)
	armory.set("shot_exclude", [])
	if int(armory.call("mag")) < ammo_before:
		shots += 1
		last_dir = dir
		last_origin = origin
		_jolt(veh)
		_flash_now(origin, dir)
		if ActionsBalance.DRIVEBY_CASING:
			_drop_casing(origin, veh)
		Events.send("driveby_shot", {"pos": origin, "dir": dir, "weapon": String(armory.get("current")), "spread": last_spread})
	return res


func _spread(dir: Vector3, deg: float) -> Vector3:
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var right := dir.cross(up).normalized()
	var upv := right.cross(dir).normalized()
	var ang := deg_to_rad(deg) * sqrt(rng.randf())
	var rot := rng.randf() * TAU
	return (dir + (right * cos(rot) + upv * sin(rot)) * tan(ang)).normalized()


## Mündungsfeuer am Fenster, dieselben Bilder wie zu Fuß, nur größer (die Kamera steht hinter dem Wagen).
func _flash_now(origin: Vector3, dir: Vector3) -> void:
	var v := sys.game.get("current_vehicle") as Node3D
	if v == null:
		return
	var id := String(armory.get("current"))
	if _flash == null or not is_instance_valid(_flash) or _flash_parent != v or _flash_id != id:
		if _flash != null and is_instance_valid(_flash):
			_flash.queue_free()
		_flash = MuzzleFx.create(id)
		_flash_parent = v
		_flash_id = id
		if _flash == null:
			return
		v.add_child(_flash)
	_flash.look_at_from_position(origin + dir * 0.35, origin + dir * 2.0, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)
	_flash.scale = Vector3.ONE * 1.9
	_flash.fire()


## Der Schuss rüttelt an der Kamera hinter dem Wagen (Pausenmenü „Rückstoß“ und „Kamerabewegung“ gelten auch hier).
func _jolt(veh: Variant) -> void:
	sys.player.gun_recoil.clear()
	var much := float(ActionsBalance.DRIVEBY_JOLT.get(String(armory.get("current")), 0.1)) * GunRecoil.strength() * HandMotion.amount()
	if veh is Vehicle:
		(veh as Vehicle).shake = minf(maxf((veh as Vehicle).shake, 0.0) + much, 0.4)


## Die Hülse fällt neben dem Wagen auf die Straße.
func _drop_casing(origin: Vector3, veh: Variant) -> void:
	var side := -(veh as Node3D).global_basis.x if veh is Node3D else Vector3.LEFT
	var at := origin + side * rng.randf_range(0.4, 0.9) + Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
	var y := GunFx.floor_below(sys.player.get_world_3d(), at, 4.0)
	if y < -1.0e5:
		return
	at.y = y
	var turn := Basis(Vector3.UP, rng.randf() * TAU)
	var sound: Object = armory.get("audio")
	var sound_id := sound.get_instance_id() if sound != null else 0
	sys.get_tree().create_timer(0.42, false).timeout.connect(func() -> void:
		if GunFx.current != null:
			GunFx.current.casing(Transform3D(turn * Basis(Vector3.RIGHT, PI * 0.5), at), false)
		var out := instance_from_id(sound_id) if sound_id != 0 else null
		if out != null:
			out.call("casing", at, false))


func tick(delta: float) -> void:
	if _flash != null and is_instance_valid(_flash):
		_flash.step(delta)
	if armory == null or not ActionsBalance.DRIVEBY_ENABLED or not in_car() or GameState.down or sys.game.menus.is_open() or sys.game.busy_scene:
		return
	var p: Player = sys.player
	var origin := muzzle_world()
	p.global_position = origin - Vector3(0, Player.EYE_HEIGHT, 0)      # der unsichtbare Spieler sitzt am Fenster (Mündungsort, Schussereignisse)
	if Input.is_action_just_pressed("weapon_toggle"):
		toggle()
	if Input.is_action_just_pressed("reload") and bool(armory.call("drawn")):
		armory.call("start_reload")
	if not car_ok():
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var auto := bool(armory.call("current_def").get("auto", false))
	if test_fire or (captured and ((auto and Input.is_action_pressed("attack")) or (not auto and Input.is_action_just_pressed("attack")))):
		if float(armory.get("cooldown")) <= 0.0:
			fire()


## Q im Auto: erlaubte Waffe ziehen oder wegstecken.
func toggle() -> void:
	if bool(armory.call("armed")):
		armory.call("holster")
		return
	var owned: Dictionary = armory.get("owned")
	var last := String(armory.get("last_used"))
	if owned.has(last) and weapon_ok(last):
		armory.call("draw", last)
		return
	for id in ActionsBalance.DRIVEBY_ALLOWED:
		if owned.has(id):
			armory.call("draw", id)
			return
