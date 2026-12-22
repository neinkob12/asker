class_name WantedHud
extends CanvasLayer
## Anzeige der Fahndung (Auftrag 55, Strang `wanted`; Aussehen neu mit 56, Strang `hud`): fünf Sterne oben rechts, frei auf dem Bild.
## Gefüllt bis zur Stufe, der Rest als Umriss; ein neuer Stern springt auf. Solange eine Streife den Täter erkennt, wechselt das Leuchten
## zwischen Weiß und Gold; suchen sie nur noch, blinken die Sterne langsam aus und ein. Daneben steht kurz „GESUCHT“ bzw. „SIE SUCHEN DICH“.
## Ab Stufe 3 zeigt ein Pfeil zur nächsten Streife. Liegt über dem Bestand-HUD (`hud.gd` bleibt unberührt). Kennt nur die Welt-Lage,
## die das System ihr gibt (`set_state`).

const B := preload("res://scripts/wanted/wanted_balance.gd")
const GOLD := Color(1.0, 0.82, 0.25)
const RED := Color(1.0, 0.3, 0.25)
const TEXT_HOLD := 4.0                  # so lange steht der Text nach einem Wechsel der Lage
const DIM := Color(1, 1, 1, 0.42)

var level := 0
var seen := false                       # eine Streife erkennt den Täter gerade
var searching := false                  # niemand sieht ihn, sie suchen
var target := Vector3.ZERO              # Weltpunkt der nächsten Streife (Pfeil)
var show_arrow := false
var camera: Camera3D
var tip_panel: Control                  # Hinweise der ersten Minute (oben Mitte), solange sie zu sehen sind
var clock_label: Control                # Uhr im HUD des Kerns: die Sterne hängen darunter

var _panel: VBoxContainer
var _stars: Array[Star] = []
var _text_left := 0.0
var _text: Label
var _arrow: Control
var _t := 0.0
var _applied := false                   # `set_state` lief mindestens einmal


func setup(cam: Camera3D) -> void:
	camera = cam
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = VBoxContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 1)
	_text = UiStyle.text("GESUCHT", 19, UiStyle.WHITE, UiStyle.F.NUM)
	_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_text)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(6, 0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	for i in 5:
		var l := Star.new()
		l.modulate = DIM
		row.add_child(l)
		_stars.append(l)
	_panel.add_child(row)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left -= UiStyle.MARGIN - 4.0
	_panel.offset_right -= UiStyle.MARGIN - 4.0
	_panel.offset_top = B.HUD_TOP
	_panel.visible = false
	_place()
	_arrow = Control.new()
	_arrow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	add_child(_arrow)


## Die Sterne hängen unter dem Feld der Uhr (Auftrag 56: vorher eine feste Höhe, die Zeile mit dem Wochentag lag darunter). Gemessen wird
## der echte untere Rand, also stimmt es bei jeder Auflösung und Schriftgröße.
func _place() -> void:
	var top := B.HUD_TOP
	if clock_label != null and is_instance_valid(clock_label) and clock_label.is_inside_tree():
		var box: Control = clock_label
		while box != null and not box is PanelContainer:
			box = box.get_parent() as Control
		if box != null and box.size.y > 1.0:
			var to_mine := _panel.get_viewport_transform().affine_inverse() * box.get_viewport_transform()
			top = (to_mine * box.get_global_rect()).end.y + B.HUD_GAP
	if tip_panel != null and is_instance_valid(tip_panel) and tip_panel.is_visible_in_tree():
		var tip := _panel.get_viewport_transform().affine_inverse() * tip_panel.get_viewport_transform()
		top = maxf(top, (tip * tip_panel.get_global_rect()).end.y + B.HUD_GAP)      # Hinweis der ersten Minute: darunter
	if absf(_panel.offset_top - top) > 0.5:
		_panel.offset_top = top
		_panel.offset_bottom = top + _panel.get_combined_minimum_size().y


func panel_rect() -> Rect2:
	return _panel.get_global_rect()


func set_state(new_level: int, is_seen: bool, is_searching: bool) -> void:
	# Unverändert: nichts neu setzen (das Blinken der Sterne läuft in `_process` weiter). Die Lage kommt vom System bei jedem
	# Physik-Schritt und bei jedem Stufenwechsel, nicht erst im Zeichentakt, sonst hinkt die Anzeige (und jede Prüfung, die nur
	# Physik-Schritte abwartet) um ein Bild hinterher.
	if _applied and new_level == level and is_seen == seen and is_searching == searching:
		return
	var old := level
	if not _applied or is_seen != seen or new_level != level:
		_text_left = TEXT_HOLD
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
		_stars[i].lit = i < level
		if i < level and i >= old:
			_stars[i].pop()
	_text.text = "GESUCHT" if seen else ("SIE SUCHEN DICH" if searching else "GESUCHT")


## Wie viele Sterne leuchten (für Prüfungen): 0, wenn die Anzeige zu ist.
func lit_stars() -> int:
	return level if _panel != null and _panel.visible else 0


func panel_visible() -> bool:
	return _panel != null and _panel.visible


## Rückt die Sterne um so viele Pixel vom rechten Rand weg (das Handy ist offen).
func shift_by(px: float) -> void:
	_panel.offset_right = -UiStyle.MARGIN + 4.0 - px
	_panel.offset_left = _panel.offset_right - _panel.get_combined_minimum_size().x


func _process(delta: float) -> void:
	_t += delta
	if level <= 0:
		return
	_place()
	if seen:
		# erkannt: die Sterne leuchten im Wechsel gold und weiß
		var k := absf(sin(_t * 6.0))
		for i in level:
			_stars[i].modulate = GOLD.lerp(Color.WHITE, k * 0.75)
	elif searching:
		# niemand sieht ihn: sie blinken langsam aus
		var k := 0.35 + 0.65 * (0.5 + 0.5 * sin(_t * 3.6))
		for i in level:
			_stars[i].modulate = Color(GOLD, k)
	_text_left = maxf(_text_left - delta, 0.0)
	_text.modulate.a = clampf(_text_left * 2.0, 0.0, 1.0)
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
	p = MapMath.ring_point(_arrow.size, dir)          # gezeichnet auf dem Ring um die Mitte, frei von den Ecken
	MapDraw.arrow(_arrow, p, dir, 12.0, UiStyle.LAW)
	HudIcons.draw(_arrow, "cop", p - dir * 24.0, 22.0, UiStyle.LAW)


var arrow_state := {}                   # letzte gezeichnete Lage des Pfeils (für Prüfungen), leer = kein Pfeil



## Ein Stern: gefüllt oder als Umriss; `pop` lässt ihn beim Dazukommen groß aufspringen.
class Star extends Control:
	var lit := false:
		set(v):
			if v != lit:
				lit = v
				queue_redraw()
	var grow := 0.0
	var _tween: Tween

	func _init() -> void:
		custom_minimum_size = Vector2(B.STAR_SIZE + 2, B.STAR_SIZE + 4)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func pop() -> void:
		if not is_inside_tree():
			return
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_method(func(v: float) -> void:
			grow = v
			queue_redraw(), 1.0, 0.0, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)

	func _draw() -> void:
		var s := float(B.STAR_SIZE) * (1.0 + grow * 1.1)
		HudIcons.draw(self, "star" if lit else "star_ring", size * 0.5, s, Color.WHITE if lit else Color(1, 1, 1, 1), 0.6)
