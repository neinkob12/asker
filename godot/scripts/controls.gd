extends Node
## Autoload "Controls": legt die Tastenbelegung an (ohne Eintrag in project.godot, damit sie hier lesbar bleibt).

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
}


func _init() -> void:
	for action in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = KEYS[action]
		InputMap.action_add_event(action, ev)
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", mb)
