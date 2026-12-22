class_name CheckMark
extends Control
## Kleines Zeichen vor einem Schritt (Auftrag 54, Gerüst): `DONE` ein grüner Haken, `CURRENT` eine goldene Raute,
## `TODO` eine leere Raute. Gezeichnet, weil nicht jede Schrift Häkchen hat.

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
	var r := 6.5
	var gem := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)])
	match mode:
		Mode.DONE:
			HudIcons.draw(self, "check", c, 18.0, UiStyle.CLEAN)
		Mode.CURRENT:
			draw_colored_polygon(gem.slice(0, 4), UiStyle.MISSION)
		_:
			draw_polyline(gem, UiStyle.DIM, 1.5, true)
