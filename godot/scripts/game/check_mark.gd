class_name CheckMark
extends Control
## Kleines Zeichen vor einem Schritt (Auftrag 54, Gerüst): `DONE` ein grüner Haken, `CURRENT` ein heller Ring mit Punkt,
## `TODO` ein matter Ring. Gezeichnet, weil nicht jede Schrift Häkchen hat.

enum Mode { TODO, CURRENT, DONE }

var mode := Mode.TODO:
	set(v):
		mode = v
		queue_redraw()


func _init(start_mode: Mode = Mode.TODO) -> void:
	mode = start_mode
	custom_minimum_size = Vector2(20, 20)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN


func _draw() -> void:
	var c := size * 0.5 + Vector2(0, 2)
	match mode:
		Mode.DONE:
			draw_circle(c, 8.0, Glass.MONEY_CLEAN.darkened(0.45))
			draw_polyline(PackedVector2Array([c + Vector2(-4, 0), c + Vector2(-1, 3.5), c + Vector2(4.5, -3.5)]), Glass.MONEY_CLEAN, 2.2, true)
		Mode.CURRENT:
			draw_arc(c, 7.5, 0.0, TAU, 24, GameBalance.COLORS["mission"], 2.0, true)
			draw_circle(c, 3.0, GameBalance.COLORS["mission"])
		_:
			draw_arc(c, 7.5, 0.0, TAU, 24, Glass.DIM, 1.5, true)
