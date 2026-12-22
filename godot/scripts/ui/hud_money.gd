class_name HudMoney
extends Control
## Eine Geldsorte mit Zähler (Auftrag 56, Strang hud): Die Summe läuft zum neuen Stand, darunter steht kurz der Unterschied (+ hell, − rot).

const HOLD := 6.0

var color := UiStyle.CLEAN
var icon := "cash"
var value := 0.0
var shown := 0.0
var delta_sum := 0.0
var _delta_left := 0.0
var _init_done := false
var fade: HudFade


func _init(c: Color, icon_name: String) -> void:
	color = c
	icon = icon_name
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(230, 36)
	fade = HudFade.new(self, HOLD)


func set_value(v: float) -> void:
	if not _init_done:
		_init_done = true
		value = v
		shown = v
		queue_redraw()
		return
	if absf(v - value) < 0.5:
		value = v
		return
	delta_sum = (delta_sum if _delta_left > 0.0 else 0.0) + v - value
	_delta_left = HOLD * 0.75
	value = v
	fade.poke()
	queue_redraw()


## Setzt den Betrag ohne „+/−“ daneben (Auftrag 56: ein geladener Stand ist kein Gewinn).
func jump(v: float) -> void:
	value = v
	shown = v
	delta_sum = 0.0
	_delta_left = 0.0
	fade.poke()
	queue_redraw()


func tick(delta: float, force: bool) -> void:
	fade.tick(delta, force)
	if _delta_left > 0.0:
		_delta_left -= delta
		if _delta_left <= 0.0:
			delta_sum = 0.0
			queue_redraw()
	if shown != value:
		shown = move_toward(shown, value, maxf(absf(value - shown) * delta * 5.0, delta * 40.0))
		queue_redraw()


func _draw() -> void:
	var t := Glass.euro(shown)
	var y := 28.0
	UiStyle.draw_text(self, Vector2(size.x, y), t, 32, color, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	var x := size.x - UiStyle.text_width(t, 32, UiStyle.F.NUM)
	HudIcons.draw(self, icon, Vector2(x - 24, y - 11), 27.0, color)
	if absf(delta_sum) >= 0.5:
		var d := ("+" if delta_sum > 0.0 else "") + Glass.euro(delta_sum)
		UiStyle.draw_text(self, Vector2(x - 48, y - 2), d, 23, UiStyle.WHITE if delta_sum > 0.0 else UiStyle.DANGER, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
