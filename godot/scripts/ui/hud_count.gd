class_name HudCount
extends Control
## Kleiner Bestand mit Symbol (Ware in Gramm, Joints), erscheint bei Änderung (Auftrag 56, Strang hud).

var color := UiStyle.GOODS
var icon := "leaf"
var suffix := ""
var value := 0
var bump := 0.0
var _init_done := false
var fade: HudFade


func _init(c: Color, icon_name: String, unit := "") -> void:
	color = c
	icon = icon_name
	suffix = unit
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(230, 30)
	fade = HudFade.new(self, 6.0)


func set_value(v: int) -> void:
	if v == value and _init_done:
		return
	if _init_done:
		fade.poke()
		bump = 1.0
	_init_done = true
	value = v
	queue_redraw()


func tick(delta: float, force: bool) -> void:
	fade.tick(delta, force)
	if bump > 0.0:
		bump = maxf(bump - delta * 3.0, 0.0)
		queue_redraw()


func _draw() -> void:
	var t := str(value) + suffix
	UiStyle.draw_text(self, Vector2(size.x, 23), t, 25, color.lerp(Color.WHITE, bump), UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	HudIcons.draw(self, icon, Vector2(size.x - UiStyle.text_width(t, 25, UiStyle.F.NUM) - 21, 14), 24.0 + 5.0 * bump, color)
