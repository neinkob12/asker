extends Node
## Weiche Kamera (Auftrag 56): Beim Ein- und Aussteigen fährt der Blick in gut einer halben Sekunde an seinen neuen Platz, statt zu
## springen, mit Türgeräusch. Beim Verhandeln rückt das Gegenüber näher. Eine eigene Zwischenkamera übernimmt nur diese kurze Zeit; wird
## dabei eine andere Kamera gesetzt (Verhaftung, Tod), gibt sie sofort ab. Steuerung und Physik merken davon nichts.
## Dazu drei kurze Momente in der Ich-Sicht: am Boden zieht sich das Bild zusammen, bei der Festnahme geht der Blick zum Beamten und auf
## die Hände (`arrest_shot`), beim Aufwachen öffnen sich die Lider (`wake_shot`). Die letzten beiden ruft der Kern auf (`main.gd`).

var sys: Node
var game: Node
var cam: Camera3D
var blending := 0.0                      # 0 = keine Fahrt, sonst Restzeit
var _time := 1.0
var _from := Transform3D.IDENTITY
var _from_fov := 78.0
var _last := Transform3D.IDENTITY
var _last_fov := 78.0
var _target: Camera3D
var _trade := 0.0
var _near_fov := FeelBalance.TRADE_FOV
var _dead := 0.0                         # 0 bis 1: so lange liegt man schon
var _wake := 0.0                         # Restzeit des Aufwachens
var _lids: Array[ColorRect] = []


func setup(s: Node) -> void:
	sys = s
	game = s.game
	process_mode = Node.PROCESS_MODE_ALWAYS     # das Handelsfenster hält das Spiel an
	process_priority = 900                       # nach allen, die Kameras bewegen
	cam = Camera3D.new()
	cam.top_level = true
	add_child(cam)
	cam.clear_current(false)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	for i in 2:
		var lid := ColorRect.new()
		lid.color = Color(0.012, 0.010, 0.012)
		lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lid.visible = false
		layer.add_child(lid)
		_lids.append(lid)
	Events.on("vehicle_entered", _on_enter)
	Events.on("vehicle_exited", _on_exit)


func _exit_tree() -> void:
	Events.off("vehicle_entered", _on_enter)
	Events.off("vehicle_exited", _on_exit)


func _on_enter(_d: Dictionary) -> void:
	sys.sound_here("car_door_open", -9.0)
	get_tree().create_timer(FeelBalance.ENTER_TIME * 0.75).timeout.connect(func() -> void: sys.sound_here("car_door_shut", -6.0))
	_blend(FeelBalance.ENTER_TIME)


func _on_exit(_d: Dictionary) -> void:
	sys.sound_here("car_door_open", -9.0)
	get_tree().create_timer(FeelBalance.EXIT_TIME).timeout.connect(func() -> void: sys.sound_here("car_door_shut", -7.0))
	_blend(FeelBalance.EXIT_TIME)


func _blend(time: float) -> void:
	var now := get_viewport().get_camera_3d()
	if now == null or game.busy_scene or _last == Transform3D.IDENTITY:
		return
	if now == cam:
		return
	_target = now
	_from = _last
	_from_fov = _last_fov
	if _from.origin.distance_to(now.global_position) > 14.0:      # Sprung quer durch die Stadt: keine Fahrt
		return
	_time = time
	blending = time
	cam.near = now.near
	cam.far = now.far
	cam.cull_mask = now.cull_mask
	cam.environment = now.environment
	cam.attributes = now.attributes
	cam.global_transform = _from
	cam.fov = _from_fov
	cam.make_current()


func _process(delta: float) -> void:
	if not game.game_ready:
		return
	if blending > 0.0:
		_step(delta)
	else:
		var now := get_viewport().get_camera_3d()
		if now != null and now != cam:
			_last = now.global_transform
			_last_fov = now.fov
	_tick_trade(delta)
	_tick_dead(delta)
	if _wake > 0.0:
		_tick_wake(delta)


func _step(delta: float) -> void:
	if not is_instance_valid(_target) or get_viewport().get_camera_3d() != cam:
		blending = 0.0                            # jemand anders hat die Kamera: gut so
		return
	blending -= delta
	if blending <= 0.0 or game.busy_scene:
		blending = 0.0
		_target.make_current()
		return
	var k := smoothstep(0.0, 1.0, 1.0 - blending / _time)
	cam.global_transform = _from.interpolate_with(_target.global_transform, k)
	cam.fov = lerpf(_from_fov, _target.fov, k)


## Verhandeln und Handy: das Bild rückt etwas näher, solange es dauert.
func _tick_trade(delta: float) -> void:
	var phone: Variant = game.systems["deal"].get("phone") if game.systems.has("deal") else null
	var want := 0.0
	if String(game.menus.kind) == "trade":
		want = 1.0
		_near_fov = FeelBalance.TRADE_FOV
	elif phone != null and phone.is_open():
		want = 1.0
		_near_fov = FeelBalance.PHONE_FOV
	if want == 0.0 and _trade == 0.0:
		return
	_trade = move_toward(_trade, want, delta * 3.0)
	if game.player.camera.current and not game.player.aiming:
		game.player.camera.fov = lerpf(Player.BASE_FOV, _near_fov, smoothstep(0.0, 1.0, _trade))


func _tick_dead(delta: float) -> void:
	if not GameState.down:
		_dead = 0.0
		return
	_dead = minf(_dead + delta / FeelBalance.DEATH_TIME, 1.0)
	if game.player.camera.current:
		game.player.camera.fov = lerpf(Player.BASE_FOV, FeelBalance.DEATH_FOV, smoothstep(0.0, 1.0, _dead))


## Festnahme: Blick zum nächsten Beamten, dann hinunter auf die Hände (den Klick spielt `soundbed.gd`). Dauert `ARREST_TIME`, danach blendet der Kern ab.
func arrest_shot() -> void:
	var pl: Player = game.player
	var officer: Node3D = null
	for n: Node3D in get_tree().get_nodes_in_group("officers"):
		if n.global_position.distance_to(pl.global_position) < minf(9.0, officer.global_position.distance_to(pl.global_position) if officer != null else 9.0):
			officer = n
	var t := 0.0
	var yaw := pl.rotation.y
	var pitch := pl.pitch
	while t < FeelBalance.ARREST_TIME:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		t += get_process_delta_time()
		var k := t / FeelBalance.ARREST_TIME
		if is_instance_valid(officer):
			var to := officer.global_position + Vector3(0, 1.6, 0) - pl.camera.global_position
			pl.rotation.y = lerp_angle(yaw, atan2(-to.x, -to.z), smoothstep(0.0, 0.45, k))
		pl.pitch = lerpf(lerpf(pitch, 0.02, smoothstep(0.0, 0.4, k)), -0.75, smoothstep(0.55, 1.0, k))


## Aufwachen: Man liegt, die Lider gehen zweimal auf, der Blick kommt von der Decke herunter, man setzt sich auf.
func wake_shot() -> void:
	_wake = FeelBalance.WAKE_TIME
	game.player.down_t = 1.0
	game.player.pitch = 0.55
	_set_lids(0.0)


func _tick_wake(delta: float) -> void:
	_wake = maxf(_wake - delta, 0.0)
	var k := 1.0 - _wake / FeelBalance.WAKE_TIME
	var pl: Player = game.player
	if k < 0.4:
		pl.down_t = 1.0                              # erst gucken, dann aufstehen
	pl.pitch = move_toward(pl.pitch, 0.0, delta * 0.45 * smoothstep(0.25, 0.6, k))
	if pl.camera.current:
		pl.camera.fov = lerpf(62.0, Player.BASE_FOV, smoothstep(0.3, 1.0, k))
	# auf einen Spalt, wieder zu, dann ganz
	var open := 0.0
	if k < 0.22:
		open = 0.38 * smoothstep(0.0, 0.18, k)
	elif k < 0.34:
		open = 0.38 * (1.0 - smoothstep(0.22, 0.32, k))
	else:
		open = smoothstep(0.34, 0.62, k)
	_set_lids(1.0 if _wake <= 0.0 else open)


func _set_lids(open: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var h := size.y * 0.5 * (1.0 - open) + 1.0
	for i in 2:
		_lids[i].visible = open < 0.995
		_lids[i].size = Vector2(size.x, h)
		_lids[i].position = Vector2(0.0, 0.0 if i == 0 else size.y - h)
