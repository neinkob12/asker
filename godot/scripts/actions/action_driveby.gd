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
var _flash: OmniLight3D = null
var _flash_t := 0.0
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
		sys.player.recoil_off = 0.0
		_flash_now(origin)
		if ActionsBalance.DRIVEBY_CASING:
			Sfx.play_at("click", origin + Vector3(0, -0.3, 0), -12.0)
		Events.send("driveby_shot", {"pos": origin, "dir": dir, "weapon": String(armory.get("current")), "spread": last_spread})
	return res


func _spread(dir: Vector3, deg: float) -> Vector3:
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var right := dir.cross(up).normalized()
	var upv := right.cross(dir).normalized()
	var ang := deg_to_rad(deg) * sqrt(rng.randf())
	var rot := rng.randf() * TAU
	return (dir + (right * cos(rot) + upv * sin(rot)) * tan(ang)).normalized()


func _flash_now(origin: Vector3) -> void:
	var v := sys.game.get("current_vehicle") as Node3D
	if v == null:
		return
	if _flash == null or not is_instance_valid(_flash) or _flash_parent != v:
		_flash = OmniLight3D.new()
		_flash.omni_range = 5.0
		_flash.light_energy = 3.0
		_flash.light_color = Color(1.0, 0.82, 0.55)
		_flash.shadow_enabled = false
		v.add_child(_flash)
		_flash_parent = v
	_flash.global_position = origin
	_flash.visible = true
	_flash_t = 0.05


func tick(delta: float) -> void:
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0 and _flash != null and is_instance_valid(_flash):
			_flash.visible = false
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
