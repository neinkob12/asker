class_name HudSwitches
extends Control
## Schalter des Fahrzeugs neben dem Tacho (Auftrag 56, Strang hud), untereinander: Taste, Name, Lämpchen. An leuchtet in der Farbe der
## Polizei, aus steht gedämpft. `set_items([[Taste, Name, an], …])`; leere Liste = weg. Zeichnet nur bei Änderungen.

const ROW := 30.0

var items: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_items(list: Array) -> void:
	if list == items:
		return
	items = list
	visible = not items.is_empty()
	var w := 0.0
	for it in items:
		w = maxf(w, 26.0 + 9.0 + UiStyle.text_width(String(it[1]).to_upper(), 20, UiStyle.F.NUM) + 20.0)
	custom_minimum_size = Vector2(w, items.size() * ROW)
	reset_size()
	queue_redraw()


## Dasselbe als Text (für Prüfungen), leer = nicht zu sehen.
func plain() -> String:
	var out := PackedStringArray()
	for it in items:
		out.append("%s  %s %s" % [it[0], it[1], "an" if it[2] else "aus"])
	return " | ".join(out) if visible else ""


func _draw() -> void:
	for i in items.size():
		var on: bool = items[i][2]
		var y := i * ROW + 2.0
		var x := UiPrompt.draw_key(self, Vector2(0, y), String(items[i][0])) + 9.0
		var label := String(items[i][1]).to_upper()
		UiStyle.draw_text(self, Vector2(x, y + 20.0), label, 20, UiStyle.WHITE if on else UiStyle.DIM, UiStyle.F.NUM)
		x += UiStyle.text_width(label, 20, UiStyle.F.NUM) + 8.0
		var lamp := UiStyle.slab(Rect2(x, y + 7.0, 9.0, 12.0), 3.0)
		draw_colored_polygon(lamp, UiStyle.LAW if on else UiStyle.TRACK)
