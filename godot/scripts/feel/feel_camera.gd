extends Node
## Weiche Kamera (Auftrag 56): Beim Ein- und Aussteigen fährt der Blick in gut einer halben Sekunde an seinen neuen Platz, statt zu
## springen, mit Türgeräusch. Beim Verhandeln rückt das Gegenüber näher. Eine eigene Zwischenkamera übernimmt nur diese kurze Zeit; wird
## dabei eine andere Kamera gesetzt (Verhaftung, Tod), gibt sie sofort ab. Steuerung und Physik merken davon nichts.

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


func setup(s: Node) -> void:
	sys = s
	game = s.game
	process_mode = Node.PROCESS_MODE_ALWAYS     # das Handelsfenster hält das Spiel an
	process_priority = 900                       # nach allen, die Kameras bewegen
	cam = Camera3D.new()
	cam.top_level = true
	add_child(cam)
	cam.clear_current(false)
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


func _tick_trade(delta: float) -> void:
	var want := 1.0 if String(game.menus.kind) == "trade" else 0.0
	if want == 0.0 and _trade == 0.0:
		return
	_trade = move_toward(_trade, want, delta * 3.0)
	if game.player.camera.current and not game.player.aiming:
		game.player.camera.fov = lerpf(Player.BASE_FOV, FeelBalance.TRADE_FOV, smoothstep(0.0, 1.0, _trade))
