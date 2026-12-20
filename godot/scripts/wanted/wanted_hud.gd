class_name WantedHud
extends CanvasLayer
## Anzeige der Fahndung (Auftrag 55, Strang `wanted`), im Glas-Look wie die anderen Anzeigen: fünf Sterne oben in der Mitte
## (gefüllt bis zur Stufe, blinkend, solange eine Streife den Täter erkennt), darunter „GESUCHT“, und ab Stufe 3 ein Pfeil am
## Bildrand, der zur nächsten Streife zeigt. Liegt über dem Bestand-HUD (`hud.gd` bleibt unberührt). Kennt nur die Welt-Lage,
## die das System ihr gibt (`set_state`).

const B := preload("res://scripts/wanted/wanted_balance.gd")
const STAR := "★"
const GOLD := Color(1.0, 0.82, 0.25)
const RED := Color(1.0, 0.3, 0.25)
const DIM := Color(1, 1, 1, 0.22)

var level := 0
var seen := false                       # eine Streife erkennt den Täter gerade
var searching := false                  # niemand sieht ihn, sie suchen
var target := Vector3.ZERO              # Weltpunkt der nächsten Streife (Pfeil)
var show_arrow := false
var camera: Camera3D

var _panel: PanelContainer
var _stars: Array[Label] = []
var _text: Label
var _arrow: Control
var _t := 0.0
var _applied := false                   # `set_state` lief mindestens einmal


func setup(cam: Camera3D) -> void:
	camera = cam
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = Glass.panel(Glass.BG, 14, 10)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	for i in 5:
		var l := Glass.label(STAR, B.STAR_SIZE, DIM)
		row.add_child(l)
		_stars.append(l)
	_text = Glass.label("GESUCHT", 12, RED)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(row)
	v.add_child(_text)
	_panel.add_child(v)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.offset_top = B.HUD_TOP
	_panel.visible = false
	_arrow = Control.new()
	_arrow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	add_child(_arrow)


func set_state(new_level: int, is_seen: bool, is_searching: bool) -> void:
	# Unverändert: nichts neu setzen (das Blinken der Sterne läuft in `_process` weiter). Die Lage kommt vom System bei jedem
	# Physik-Schritt und bei jedem Stufenwechsel, nicht erst im Zeichentakt, sonst hinkt die Anzeige (und jede Prüfung, die nur
	# Physik-Schritte abwartet) um ein Bild hinterher.
	if _applied and new_level == level and is_seen == seen and is_searching == searching:
		return
	_applied = true
	level = new_level
	seen = is_seen
	searching = is_searching
	_panel.visible = level > 0
	if level <= 0:
		_arrow.queue_redraw()
		return
	for i in 5:
		_stars[i].modulate = GOLD if i < level else DIM
	_text.text = "GESUCHT" if seen else ("SIE SUCHEN DICH" if searching else "GESUCHT")


## Wie viele Sterne leuchten (für Prüfungen): 0, wenn die Anzeige zu ist.
func lit_stars() -> int:
	return level if _panel != null and _panel.visible else 0


func panel_visible() -> bool:
	return _panel != null and _panel.visible


func _process(delta: float) -> void:
	_t += delta
	if level <= 0:
		return
	if seen:
		# blinkende Sterne, solange eine Streife den Täter erkennt
		var k := 0.55 + 0.45 * absf(sin(_t * 6.0))
		for i in level:
			_stars[i].modulate = Color(GOLD.r, GOLD.g * k, GOLD.b * k)
	_arrow.queue_redraw()


## Wo der Pfeil sitzt: {pos, dir} am Bildrand, oder leer, wenn `target` im Bild liegt (oder die Anzeige aus ist).
## Reine Rechnung ohne Zeichnen, damit sie sich prüfen lässt.
func arrow_for(world_pos: Vector3, view_size: Vector2) -> Dictionary:
	if level < B.ARROW_FROM_LEVEL or camera == null or not is_instance_valid(camera) or view_size.x < 4.0 * B.ARROW_MARGIN or view_size.y < 4.0 * B.ARROW_MARGIN:
		return {}
	# Kamera nicht im Baum (Spielende, Neuanfang) oder ein Ziel ohne Zahl: kein Pfeil, statt auf einem Nichts zu rechnen
	if not camera.is_inside_tree() or camera.get_viewport() == null or not world_pos.is_finite():
		return {}
	var center := view_size * 0.5
	var dir := Vector2.ZERO
	if camera.is_position_behind(world_pos):
		# hinter dem Spieler: Pfeil unten, zur Seite, auf der das Ziel liegt
		var to := world_pos - camera.global_position
		var right := camera.global_transform.basis.x
		var sx := to.dot(right)
		dir = Vector2(signf(sx) if absf(sx) > 0.5 else 1.0, 0.9)
	else:
		# `unproject_position` rechnet in Pixeln des Fensters der Kamera; `view_size` ist die Größe der Zeichenfläche. Beide sind im
		# Spiel gleich, im Headless-Lauf nicht (dort 64 x 64): erst umrechnen, dann vergleichen.
		var sp := camera.unproject_position(world_pos)
		var vp_size := camera.get_viewport().get_visible_rect().size
		if vp_size.x > 1.0 and vp_size.y > 1.0:
			sp = sp * (view_size / vp_size)
		if Rect2(Vector2(40, 40), view_size - Vector2(80, 80)).has_point(sp):
			return {}                            # im Bild: kein Pfeil nötig
		dir = sp - center
	if dir.length() < 1.0:
		return {}
	dir = dir.normalized()
	var m := B.ARROW_MARGIN
	var edge_t := minf((view_size.x * 0.5 - m) / maxf(absf(dir.x), 0.001), (view_size.y * 0.5 - m) / maxf(absf(dir.y), 0.001))
	return {"pos": center + dir * edge_t, "dir": dir}


func _draw_arrow() -> void:
	arrow_state = {}
	if not show_arrow:
		return
	arrow_state = arrow_for(target, _arrow.size)
	if arrow_state.is_empty():
		return
	var p: Vector2 = arrow_state["pos"]
	var dir: Vector2 = arrow_state["dir"]
	var side := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([p + dir * 14.0, p - dir * 10.0 + side * 11.0, p - dir * 10.0 - side * 11.0])
	_arrow.draw_colored_polygon(pts, Color(0.25, 0.45, 1.0, 0.92))
	_arrow.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(1, 1, 1, 0.8), 2.0)


var arrow_state := {}                   # letzte gezeichnete Lage des Pfeils (für Prüfungen), leer = kein Pfeil
