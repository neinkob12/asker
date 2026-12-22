class_name HudToast
extends HBoxContainer
## Eine Mitteilung über der Karte (Auftrag 56, Strang hud): kleines Symbol, Text, schmaler Strich in der Farbe der Bedeutung.

const ICONS := {"gain": "check", "loss": "warn", "warn": "warn", "info": "info"}

var kind := "info"
var life := 5.0


static func icon_for(text: String, k: String) -> String:
	var t := text.to_lower()
	for pair in [["ware", "leaf"], [" g ", "leaf"], ["joint", "joint"], ["magazin", "ammo"], ["munition", "ammo"], ["polizei", "cop"], ["streife", "cop"], ["zeuge", "eye"], ["aufträge", "mission"],
			["auftrag", "mission"], ["mission", "mission"], ["auto", "car"], ["€", "cash"]]:
		if t.contains(pair[0]):
			return pair[1]
	return String(ICONS.get(k, "info"))


func _init(text: String, k: String, width: float) -> void:
	kind = k
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 10)
	var mark := Mark.new(icon_for(text, k), UiStyle.KIND_COLORS.get(k, UiStyle.WHITE))
	add_child(mark)
	var l := UiStyle.text(text, 19, UiStyle.WHITE if k != "loss" else Color(1.0, 0.72, 0.68), UiStyle.F.BOLD)
	l.name = "Text"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(minf(UiStyle.text_width(text, 19, UiStyle.F.BOLD) + 6.0, width - 40.0), 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(l)


class Mark extends Control:
	var icon := ""
	var color := Color.WHITE

	func _init(i: String, c: Color) -> void:
		icon = i
		color = c
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(30, 28)

	func _draw() -> void:
		draw_rect(Rect2(0, 1, 3, size.y - 2), color)
		HudIcons.draw(self, icon, Vector2(19, size.y * 0.5), 20.0, color)


## Nachricht aufs Handy: Porträt (oder Handy-Symbol), Name und Text, darunter die Taste zum Öffnen.
class Message extends HBoxContainer:
	func _init(title: String, text: String, look: Dictionary, width: float) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", 11)
		if look.is_empty():
			var m := Mark.new("phone", UiStyle.ORANGE)
			m.custom_minimum_size = Vector2(34, 40)
			m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			add_child(m)
		else:
			add_child(HudPortrait.new(look, 54.0))
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		v.add_theme_constant_override("separation", -1)
		var head := HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_constant_override("separation", 8)
		head.add_child(UiStyle.text(title, 18, UiStyle.ORANGE, UiStyle.F.BOLD))
		var cap := Control.new()
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.custom_minimum_size = Vector2(20, 20)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cap.draw.connect(func() -> void: UiPrompt.draw_key(cap, Vector2.ZERO, "P", 20.0))
		head.add_child(cap)
		v.add_child(head)
		var l := UiStyle.text(text, 18, UiStyle.WHITE)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.max_lines_visible = 3
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
		l.custom_minimum_size.x = width - (65.0 if not look.is_empty() else 45.0)
		v.add_child(l)
		add_child(v)
