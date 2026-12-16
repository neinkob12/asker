extends Node
## Autoload "Controls": legt die Tastenbelegung an (ohne Eintrag in project.godot, damit sie hier lesbar bleibt).
## Esc öffnet das Pausenmenü (nicht mehr nur die Maus freigeben).

const KEYS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"sprint": KEY_SHIFT,
	"jump": KEY_SPACE,
	"interact": KEY_E,
	"cycle_time": KEY_N,
	"toggle_clock": KEY_T,
	"toggle_help": KEY_H,
	"reset_player": KEY_R,
	"toggle_fps": KEY_F3,
	"pause": KEY_ESCAPE,
	"revive_joint": KEY_J,
	"give_up": KEY_ENTER,
	"new_game": KEY_F9,
}


func _init() -> void:
	for action in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = KEYS[action]
		InputMap.action_add_event(action, ev)
	var kp := InputEventKey.new()
	kp.physical_keycode = KEY_KP_ENTER
	InputMap.action_add_event("give_up", kp)
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_mouse("block", MOUSE_BUTTON_RIGHT)


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var mb := InputEventMouseButton.new()
	mb.button_index = button as MouseButton
	InputMap.action_add_event(action, mb)
