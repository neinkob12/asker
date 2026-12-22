extends Node
## Autoload "Controls": legt die Tastenbelegung an (ohne Eintrag in project.godot, damit sie hier lesbar bleibt).
## Esc öffnet das Pausenmenü (nicht mehr nur die Maus freigeben).
## Systeme melden ihre eigenen Tasten zur Laufzeit an (`add_key`, `add_mouse`) und müssen diese Datei nicht ändern; die Zeile
## für die Tastenhilfe geben sie gleich mit (`help_lines`, gezeigt im Pausenmenü unter "Tasten").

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
	"reset_player": KEY_F5,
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


## Zusätzliche Zeilen der Tastenhilfe (von Systemen angemeldet), in der Reihenfolge der Anmeldung.
var help_lines: Array[String] = []


## Meldet eine Taste für eine Aktion an (legt die Aktion an, wenn es sie noch nicht gibt). `help` ist die Zeile für die
## Tastenhilfe, etwa "M   Karte". Gibt false zurück, wenn die Taste schon einer anderen Aktion gehört.
## `shared`: Die Taste darf doppelt belegt sein, weil beide Aktionen nie zugleich gelten (L: Missionen zu Fuß, Blaulicht im Einsatzwagen).
func add_key(action: String, key: Key, help := "", shared := false) -> bool:
	for other in InputMap.get_actions():
		if shared or String(other) == action or String(other).begins_with("ui_"):
			continue
		for ev in InputMap.action_get_events(other):
			if ev is InputEventKey and (ev as InputEventKey).physical_keycode == key:
				push_warning("Taste %s gehört schon zur Aktion %s (gewünscht für %s)" % [OS.get_keycode_string(key), other, action])
				return false
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventKey.new()
	e.physical_keycode = key
	InputMap.action_add_event(action, e)
	add_help(help)
	return true


## Meldet eine Maustaste für eine Aktion an (mehrere Aktionen dürfen dieselbe Maustaste haben, etwa Schlagen und Schießen).
func add_mouse(action: String, button: MouseButton, help := "") -> void:
	_mouse(action, button)
	add_help(help)


func add_help(line: String) -> void:
	if line != "" and not help_lines.has(line):
		help_lines.append(line)


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var mb := InputEventMouseButton.new()
	mb.button_index = button as MouseButton
	InputMap.action_add_event(action, mb)
