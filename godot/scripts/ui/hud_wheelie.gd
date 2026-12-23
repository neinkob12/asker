class_name HudWheelie
extends Control
## Kleine Anzeige beim Fahren auf dem Hinterrad (Auftrag 66), über dem Tacho: Winkel als Balken mit der Marke des Gleichgewichts, Zeit und
## Strecke, darunter die Bestleistung. Verschwindet kurz nach dem Aufsetzen.

const SIZE := Vector2(228, 82)

var time := 0.0
var dist := 0.0
var best := Vector2.ZERO
var angle := 0.0                     # Anteil am Sturzwinkel, 0 .. 1
var mark := 0.7                      # Gleichgewicht als Anteil am Sturzwinkel
var record := false
var left := 0.0                      # so lange bleibt sie noch stehen (s)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	visible = false
	add_to_group("hud_area")
	set_meta("area_name", "Hinterrad")


func area() -> Rect2:
	return Rect2(global_position, SIZE)


func _process(delta: float) -> void:
	left -= delta
	visible = left > 0.0
	modulate.a = clampf(left / 0.4, 0.0, 1.0)
	var hud := get_parent()
	if hud != null and "right_extra" in hud:
		hud.set("right_extra", SIZE.y + 22.0 if visible else 0.0)       # die Waffe rückt darüber
	if visible:
		queue_redraw()


func _draw() -> void:
	var right := size.x
	UiStyle.draw_text(self, Vector2(right, 26), "%.1f s" % time, 30, UiStyle.MISSION if record else UiStyle.WHITE, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	UiStyle.draw_text(self, Vector2(right - 96, 26), "%d m" % int(dist), 30, UiStyle.MISSION if record else UiStyle.WHITE, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	var bar := Rect2(0, 38, right, 8)
	var off := absf(angle - mark)
	UiStyle.draw_bar(self, bar, angle, UiStyle.DANGER if angle > mark + 0.14 else (UiStyle.CLEAN if off < 0.14 else UiStyle.INFO))
	draw_rect(Rect2(bar.position.x + bar.size.x * mark - 1.5, 34, 3, 16), UiStyle.SECOND)
	var line := "Neue Bestleistung" if record else ("Best %.1f s, %d m" % [best.x, int(best.y)] if best.x > 0.0 else "Strg halten, Gas dosieren, A und D")
	UiStyle.draw_text(self, Vector2(right, 72), line, 17, UiStyle.MISSION if record else UiStyle.DIM, UiStyle.F.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
