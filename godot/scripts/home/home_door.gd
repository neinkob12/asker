class_name HomeDoor
extends StaticBody3D
## Eine Drehtür (Zimmertür, Haustür, Torflügel; Auftrag 56, Strang `wohnung`). Der Knoten sitzt in der Angel, das Blatt reicht von dort
## in +x (`width`, Vorzeichen über `side`). Sie sperrt niemanden ein: Solange sie schwingt oder jemand in ihr steckt, hat sie keine
## Kollision, und sie fällt nicht zu, solange jemand im Weg steht.

signal moved(is_open: bool)
signal used(by: Node)

var title := "Tür"
var width := 0.9
var height := 2.05
var side := 1.0                 # +1: Blatt liegt in +x der Angel, −1: in −x
var open_angle := deg_to_rad(92.0)
var speed := HomeBalance.DOOR_SPEED
var is_open := false
var want_open := false
var angle := 0.0
var hint_fn := Callable()       # eigener Hinweis `() -> String`
var use_fn := Callable()        # eigene Wirkung von E `(player)`; ohne sie auf und zu
var sound := "door"
var _shape: CollisionShape3D
var _panel: BoxShape3D
var _wait := 0.0
var _check_t := 0.0
var _query := PhysicsShapeQueryParameters3D.new()
var _base_yaw := 0.0


func build(w: float, h: float, blade_side: float, angle_deg: float, thick := 0.05) -> void:
	width = w
	height = h
	side = blade_side
	open_angle = deg_to_rad(angle_deg)
	collision_layer = 1
	collision_mask = 0
	_base_yaw = rotation.y
	_shape = CollisionShape3D.new()
	_panel = BoxShape3D.new()
	_panel.size = Vector3(w, h, thick)
	_shape.shape = _panel
	_shape.position = Vector3(side * w * 0.5, h * 0.5, 0.0)
	add_child(_shape)
	_query.collision_mask = 2 | 4 | 8       # Spieler, Fahrzeuge, Passanten
	set_physics_process(false)


func interact_hint(_player: Node) -> String:
	if hint_fn.is_valid():
		return String(hint_fn.call())
	return "E  %s %s" % [title, "schließen" if want_open else "öffnen"]


func interact(player: Node) -> void:
	used.emit(player)
	if use_fn.is_valid():
		use_fn.call(player)
	else:
		set_open(not want_open)


func set_open(on: bool, instant := false) -> void:
	if on == want_open and not instant:
		return
	want_open = on
	_wait = 0.0
	if instant:
		angle = open_angle if on else 0.0
		is_open = on
		rotation.y = _base_yaw + angle
		_shape.disabled = _blocked(angle)
		set_physics_process(_shape.disabled)
		return
	if is_inside_tree():
		HomeAudio.play_at(self, sound, -4.0)
	set_physics_process(true)


func moving() -> bool:
	return not is_equal_approx(angle, open_angle if want_open else 0.0)


## Steht jemand dort, wo das Blatt beim Winkel `a` läge?
func _blocked(a: float) -> bool:
	if not is_inside_tree():
		return false
	var yaw := Basis(Vector3.UP, _base_yaw + a)
	var parent := get_parent_node_3d().global_transform
	_query.shape = _panel
	_query.transform = parent * Transform3D(yaw, position + yaw * _shape.position)
	return not get_world_3d().direct_space_state.intersect_shape(_query, 1).is_empty()


## Steht beim Zufallen jemand irgendwo im Schwenk (drei Lagen)?
func _sweep_blocked() -> bool:
	return _blocked(0.0) or _blocked(open_angle * 0.33) or _blocked(open_angle * 0.66)


func _physics_process(delta: float) -> void:
	var goal := open_angle if want_open else 0.0
	if moving():
		if not want_open:
			_check_t -= delta
			if _check_t <= 0.0:
				_check_t = 0.12
				if _sweep_blocked():
					_wait += 0.12
					if _wait > HomeBalance.CLOSE_WAIT:
						set_open(true)          # jemand bleibt stehen: wieder ganz auf
					else:
						_check_t = 0.12
						_hold = true
						return
				_hold = false
			if _hold:
				return
		_shape.disabled = true
		angle = move_toward(angle, goal, speed * delta)
		rotation.y = _base_yaw + angle
		if not moving():
			is_open = want_open
			moved.emit(is_open)
		return
	# Angekommen: Kollision erst, wenn niemand im Blatt steckt
	if _blocked(angle):
		return
	_shape.disabled = false
	set_physics_process(false)


var _hold := false
