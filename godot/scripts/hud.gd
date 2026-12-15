class_name Hud
extends CanvasLayer
## Kleine Anzeige: Uhr, Ort, Hinweise, FPS.

var clock_label: Label
var place_label: Label
var hint_label: Label
var help_label: Label
var fps_label: Label
var center_label: Label
var speed_label: Label
var show_help := true


func _ready() -> void:
	var theme_font := ThemeDB.fallback_font
	clock_label = _label(Vector2(24, 18), 26)
	place_label = _label(Vector2(24, 52), 16)
	place_label.text = "Chlodwigplatz · Südstadt"
	place_label.modulate = Color(1, 1, 1, 0.75)
	hint_label = _label(Vector2(0, 0), 22)
	hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_label.position = Vector2(-150, -140)
	hint_label.custom_minimum_size = Vector2(300, 30)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label = _label(Vector2(0, 0), 20)
	center_label.text = "+"
	center_label.set_anchors_preset(Control.PRESET_CENTER)
	center_label.position = Vector2(-4, -14)
	center_label.modulate = Color(1, 1, 1, 0.55)
	speed_label = _label(Vector2(0, 0), 30)
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.position = Vector2(-200, -70)
	help_label = _label(Vector2(0, 0), 15)
	help_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_label.position = Vector2(24, -150)
	help_label.text = "WASD laufen · Umschalt rennen · Leertaste springen · Maus schauen · Linke Maustaste schlagen\nE Auto nehmen / aussteigen · im Auto: W/S Gas und Bremse, A/D lenken, Leertaste Handbremse\nN Tageszeit (Tag, Abend, Nacht) · T Uhr läuft · R Notfall-Reset · F3 FPS · H Hilfe · Esc Maus freigeben"
	fps_label = _label(Vector2(0, 0), 15)
	fps_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fps_label.position = Vector2(-150, 14)
	fps_label.custom_minimum_size = Vector2(130, 20)
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	add_child(l)
	return l


func _process(_delta: float) -> void:
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	help_label.visible = show_help


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		show_help = not show_help
	if event.is_action_pressed("toggle_fps"):
		fps_label.visible = not fps_label.visible
