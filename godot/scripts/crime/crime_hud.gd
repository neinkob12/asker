class_name CrimeHud
extends CanvasLayer
## Eigene Anzeige des Teils „Überfälle“ im Glas-Look (Auftrag 54), liegt über dem Bestand-HUD (`hud.gd` bleibt unberührt):
##  * Munition (Magazin / Reserve und Munitionsart) unten rechts über „Ort und Aufmerksamkeit“, nur mit gezogener Waffe;
##    bei Nahkampfwaffen nur der Name und der Balken „Ausholen“ (Auftrag 55)
##  * Auswahlleiste der Waffen im Besitz (Ziffer, Name, die gewählte hervorgehoben) über der Munition (Auftrag 55)
##  * Balken „Kasse wird geleert“ in der Bildmitte über dem Hinweis
##  * Fadenkreuz der Waffe (vier Striche, öffnen sich mit der Streuung; Schrot: ein weiter Ring; Nahkampf: ein Punkt); der Punkt
##    des Bestand-HUD wird dann ausgeblendet
##  * roter Bildrand bei einem Treffer auf den Spieler (nur mit Blut an)
##  * kurze Trefferanzeige in der Bildmitte (weiß bei Treffer, rot bei Kill)

const EDGE_SHADER := """
shader_type canvas_item;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5)) * 1.45;
	float a = smoothstep(0.35, 1.0, d) * amount;
	COLOR = vec4(0.62, 0.02, 0.03, a);
}
"""

var hud: Hud
var ammo_panel: PanelContainer
var ammo_name: Label
var ammo_label: Label
var ammo_state: Label
var robbery_panel: PanelContainer
var robbery_label: Label
var robbery_bar: ProgressBar
var edge_rect: ColorRect
var edge_mat: ShaderMaterial
var reticle: Control
var ring: Control
var charge_bar: ProgressBar
var bar_panel: PanelContainer
var bar_row: HBoxContainer
var bar_slots: Dictionary = {}           # Waffe -> {panel, number, label}
var reticle_style := "cross"             # "cross" (Striche), "ring" (Schrot), "dot" (Nahkampf)
var _bar_key := ""
var _ticks: Array[ColorRect] = []
var _marker: Control
var _marker_t := 0.0
var _edge := 0.0
var _gap := 10.0
var blood_on := true
var reticle_on := false


func setup(h: Hud) -> void:
	hud = h
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_edge()
	_build_reticle()
	_build_ammo()
	_build_bar()
	_build_robbery()


func _build_edge() -> void:
	edge_rect = ColorRect.new()
	edge_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	edge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = EDGE_SHADER
	edge_mat.shader = sh
	edge_rect.material = edge_mat
	edge_rect.visible = false
	add_child(edge_rect)


## Ring und Punkt des Fadenkreuzes (Schrot, Nahkampf).
class RingDraw extends Control:
	var radius := 20.0
	var filled := false

	func _draw() -> void:
		if filled:
			draw_circle(Vector2.ZERO, radius, Color(1, 1, 1, 0.9))
		else:
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 56, Color(1, 1, 1, 0.8), 2.0, true)
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5)
				draw_line(d * (radius - 5.0), d * (radius + 3.0), Color(1, 1, 1, 0.9), 2.0)


func _build_reticle() -> void:
	reticle = Control.new()
	reticle.set_anchors_preset(Control.PRESET_CENTER)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.visible = false
	add_child(reticle)
	ring = RingDraw.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = false
	reticle.add_child(ring)
	for i in 4:
		var t := ColorRect.new()
		t.color = Color(1, 1, 1, 0.85)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		reticle.add_child(t)
		_ticks.append(t)
	_marker = Control.new()
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.visible = false
	reticle.add_child(_marker)
	for k in 4:
		var m := ColorRect.new()
		m.size = Vector2(9, 2)
		m.pivot_offset = Vector2(4.5, 1)
		m.position = Vector2(-4.5, -1)
		m.rotation = deg_to_rad(45.0 + 90.0 * k)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var off := Vector2.from_angle(deg_to_rad(45.0 + 90.0 * k)) * 9.0
		m.position += off
		_marker.add_child(m)
	_layout_reticle()


func _layout_reticle() -> void:
	var g := _gap
	var tick_len := 9.0
	var th := 2.0
	_ticks[0].position = Vector2(-th * 0.5, -g - tick_len)
	_ticks[0].size = Vector2(th, tick_len)
	_ticks[1].position = Vector2(-th * 0.5, g)
	_ticks[1].size = Vector2(th, tick_len)
	_ticks[2].position = Vector2(-g - tick_len, -th * 0.5)
	_ticks[2].size = Vector2(tick_len, th)
	_ticks[3].position = Vector2(g, -th * 0.5)
	_ticks[3].size = Vector2(tick_len, th)


func _build_ammo() -> void:
	ammo_panel = Glass.panel(Glass.BG, 14, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	ammo_name = Glass.label("PISTOLE", 12, Glass.DIM)
	ammo_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label = Glass.label("12 / 36", 30)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_state = Glass.label("", 13, Glass.MONEY_DIRTY)
	ammo_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	charge_bar = Glass.bar(120, 6, Glass.MONEY_DIRTY)
	charge_bar.visible = false
	v.add_child(ammo_name)
	v.add_child(ammo_label)
	v.add_child(ammo_state)
	v.add_child(charge_bar)
	ammo_panel.add_child(v)
	add_child(ammo_panel)
	ammo_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	ammo_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ammo_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ammo_panel.custom_minimum_size = Vector2(150, 0)
	ammo_panel.visible = false
	_place_ammo()


## Über dem Kasten „Ort und Aufmerksamkeit“ des Bestand-HUD (seine Höhe wechselt mit der Tempoanzeige).
func _place_ammo() -> void:
	var lift := 130.0
	if hud != null and hud.attention_bar != null:
		var p := hud.attention_bar.get_parent().get_parent() as Control
		if p != null:
			lift = 20.0 + maxf(p.size.y, p.get_combined_minimum_size().y) + 12.0
	var w := ammo_panel.get_combined_minimum_size().x
	ammo_panel.offset_right = -20.0
	ammo_panel.offset_left = -20.0 - w
	ammo_panel.offset_bottom = -lift
	ammo_panel.offset_top = -lift - ammo_panel.get_combined_minimum_size().y
	_place_bar(lift + (ammo_panel.get_combined_minimum_size().y + 8.0 if ammo_panel.visible else 0.0))


## Die Auswahlleiste sitzt über der Munition (oder direkt über dem Kasten „Ort und Aufmerksamkeit“, wenn keine Waffe gezogen ist).
func _place_bar(lift: float) -> void:
	if bar_panel == null:
		return
	var w := bar_panel.get_combined_minimum_size().x
	bar_panel.offset_right = -20.0
	bar_panel.offset_left = -20.0 - w
	bar_panel.offset_bottom = -lift
	bar_panel.offset_top = -lift - bar_panel.get_combined_minimum_size().y


func _build_bar() -> void:
	bar_panel = Glass.panel(Glass.BG, 12, 8)
	bar_row = HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 6)
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_panel.add_child(bar_row)
	add_child(bar_panel)
	bar_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	bar_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar_panel.visible = false
	for id in WeaponDefs.ORDER:
		var def := WeaponDefs.get_def(String(id))
		var slot := PanelContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var num := Glass.label(str(WeaponDefs.slot_of(String(id))), 12, Glass.DIM)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var lab := Glass.label(String(def.get("short", def.get("name", "?"))), 13)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(num)
		box.add_child(lab)
		slot.add_child(box)
		slot.custom_minimum_size = Vector2(66, 0)
		slot.visible = false
		bar_row.add_child(slot)
		bar_slots[String(id)] = {"panel": slot, "number": num, "label": lab}


func _build_robbery() -> void:
	robbery_panel = Glass.panel(Glass.BG_STRONG, 12, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	robbery_label = Glass.label("Kasse wird geleert", 18)
	robbery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	robbery_bar = Glass.bar(280, 10, Glass.MONEY_DIRTY)
	v.add_child(robbery_label)
	v.add_child(robbery_bar)
	robbery_panel.add_child(v)
	add_child(robbery_panel)
	robbery_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	robbery_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	robbery_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	robbery_panel.offset_top -= 70.0
	robbery_panel.offset_bottom -= 70.0
	robbery_panel.visible = false


# --- Zustand setzen ---

## Munitionsanzeige. `kind_text` ist die Munitionsart (steht unter der Zahl, solange kein Hinweis wie „Nachladen“ da ist);
## `melee` blendet die Zahl aus (Nahkampfwaffen haben keine Munition).
func set_ammo(drawn: bool, weapon_name: String, mag: int, reserve: int, state_text: String, kind_text := "", melee := false) -> void:
	ammo_panel.visible = drawn
	if not drawn:
		_place_ammo()
		return
	ammo_name.text = weapon_name.to_upper()
	ammo_label.visible = not melee
	ammo_label.text = "%d / %d" % [mag, reserve]
	ammo_label.modulate = Color(1.0, 0.45, 0.4) if mag == 0 else Color.WHITE
	var shown := state_text if state_text != "" else kind_text
	ammo_state.text = shown
	ammo_state.visible = shown != ""
	ammo_state.add_theme_color_override("font_color", Glass.MONEY_DIRTY if state_text != "" else Glass.DIM)
	_place_ammo()


## Balken „Ausholen“ (Schläger): 0 = aus.
func set_charge(frac: float) -> void:
	if charge_bar == null:
		return
	charge_bar.visible = frac > 0.01
	charge_bar.value = clampf(frac, 0.0, 1.0) * 100.0


## Auswahlleiste: `owned` die Waffen im Besitz (Kennungen), `current` die gewählte; `visible_now` = gerade sichtbar (gezogen oder kurz nach
## einem Wechsel). Baut nur um, wenn sich etwas ändert.
func set_weapon_bar(owned: Array, current: String, visible_now: bool) -> void:
	if bar_panel == null:
		return
	var key := "%s|%s|%s" % [",".join(PackedStringArray(owned)), current, str(visible_now)]
	if key == _bar_key:
		return
	_bar_key = key
	bar_panel.visible = visible_now and not owned.is_empty()
	for id in bar_slots:
		var e: Dictionary = bar_slots[id]
		var have := owned.has(id)
		(e["panel"] as PanelContainer).visible = have
		if have:
			var sel: bool = id == current
			(e["panel"] as PanelContainer).add_theme_stylebox_override("panel", Glass.style(Color(0.2, 0.34, 0.55, 0.92) if sel else Color(0.05, 0.06, 0.08, 0.55), 8, 6))
			(e["label"] as Label).add_theme_color_override("font_color", Color.WHITE if sel else Glass.DIM)
			(e["number"] as Label).add_theme_color_override("font_color", Glass.ACCENT if sel else Glass.DIM)
	_place_ammo()


func set_robbery(active: bool, progress := 0.0, text := "Kasse wird geleert") -> void:
	robbery_panel.visible = active
	if active:
		robbery_label.text = text
		robbery_bar.value = clampf(progress, 0.0, 1.0) * 100.0


## Fadenkreuz der Waffe zeigen oder verbergen; `spread` (0..1) öffnet die Striche. `style`: "cross" (Pistole, Revolver, MP),
## "ring" (Schrot: ein weiter Ring, der mit dem Streukegel wächst), "dot" (Nahkampf: ein Punkt).
func set_reticle(on: bool, spread := 0.3, style := "cross") -> void:
	reticle_on = on
	reticle.visible = on
	reticle_style = style
	for t in _ticks:
		t.visible = style == "cross"
	ring.visible = on and style != "cross"
	(ring as RingDraw).filled = style == "dot"
	(ring as RingDraw).radius = lerpf(14.0, 46.0, clampf(spread, 0.0, 1.0)) if style == "ring" else 2.6
	ring.queue_redraw()
	if hud != null and hud.crosshair != null and hud.crosshair.get_child_count() > 0:
		var dot := hud.crosshair.get_child(0) as Control
		if dot != null:
			dot.visible = not on
	_gap = lerpf(4.0, 22.0, clampf(spread, 0.0, 1.0))
	_layout_reticle()


## Roter Bildrand (nur mit Blut an). `strength` 0..1.
func hurt_edge(strength := 1.0) -> void:
	if not blood_on:
		return
	_edge = clampf(strength * CrimeBalance.BLOOD_VIGNETTE + _edge * 0.5, 0.0, 0.95)


## Trefferanzeige: weiß bei Treffer, rot bei einem Toten.
func hit_marker(kill: bool) -> void:
	_marker_t = 0.18
	_marker.visible = true
	for m in _marker.get_children():
		(m as ColorRect).color = Color(1, 0.25, 0.2, 0.95) if kill else Color(1, 1, 1, 0.9)


func edge_amount() -> float:
	return _edge


func _process(delta: float) -> void:
	if _edge > 0.0:
		_edge = maxf(_edge - delta * 0.55, 0.0)
		edge_mat.set_shader_parameter("amount", _edge)
	edge_rect.visible = _edge > 0.01 and blood_on
	if _marker_t > 0.0:
		_marker_t -= delta
		if _marker_t <= 0.0:
			_marker.visible = false
