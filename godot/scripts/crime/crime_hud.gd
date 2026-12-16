class_name CrimeHud
extends CanvasLayer
## Eigene Anzeige des Teils „Überfälle“ im Glas-Look (Auftrag 54), liegt über dem Bestand-HUD (`hud.gd` bleibt unberührt):
##  * Munition (Magazin / Reserve) unten rechts über „Ort und Aufmerksamkeit“, nur mit gezogener Waffe
##  * Balken „Kasse wird geleert“ in der Bildmitte über dem Hinweis
##  * Fadenkreuz der Waffe (vier Striche, öffnen sich mit der Streuung); der Punkt des Bestand-HUD wird dann ausgeblendet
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


func _build_reticle() -> void:
	reticle = Control.new()
	reticle.set_anchors_preset(Control.PRESET_CENTER)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.visible = false
	add_child(reticle)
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
	v.add_child(ammo_name)
	v.add_child(ammo_label)
	v.add_child(ammo_state)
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

func set_ammo(drawn: bool, weapon_name: String, mag: int, reserve: int, state_text: String) -> void:
	ammo_panel.visible = drawn
	if not drawn:
		return
	ammo_name.text = weapon_name.to_upper()
	ammo_label.text = "%d / %d" % [mag, reserve]
	ammo_label.modulate = Color(1.0, 0.45, 0.4) if mag == 0 else Color.WHITE
	ammo_state.text = state_text
	ammo_state.visible = state_text != ""
	_place_ammo()


func set_robbery(active: bool, progress := 0.0, text := "Kasse wird geleert") -> void:
	robbery_panel.visible = active
	if active:
		robbery_label.text = text
		robbery_bar.value = clampf(progress, 0.0, 1.0) * 100.0


## Fadenkreuz der Waffe zeigen oder verbergen; `spread` (0..1) öffnet die Striche.
func set_reticle(on: bool, spread := 0.3) -> void:
	reticle_on = on
	reticle.visible = on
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
