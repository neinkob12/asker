class_name CrimeHud
extends CanvasLayer
## Anzeige des Teils „Überfälle“ (Auftrag 54, Aussehen neu mit 56, Strang hud), liegt über dem Bestand-HUD:
##  * Waffe unten rechts: Silhouette aus dem 3D-Modell, darunter Magazin groß und Reserve klein; erscheint beim Ziehen, Schießen,
##    Nachladen und Wechseln und blendet dann aus (`ammo_panel` bleibt dabei sichtbar im Sinn von `visible`, nur durchsichtig)
##  * Leiste der Waffen im Besitz (Silhouetten mit Ziffer) darüber, nur kurz nach einem Wechsel
##  * Fortschritt „Kasse wird geleert“ in der Bildmitte
##  * Fadenkreuz der Waffe (vier Striche, öffnen sich mit der Streuung; Schrot: ein weiter Ring; Nahkampf: ein Punkt); der Punkt
##    des Bestand-HUD wird dann ausgeblendet
##  * roter Bildrand bei einem Treffer auf den Spieler (nur mit Blut an) und ein Bogen, der zeigt, woher der Schuss kam (`hurt_from`)
##  * kurze Trefferanzeige in der Bildmitte (weiß bei Treffer, rot bei Kill)

const AMMO_HOLD := 6.0                   # Sekunden, die Waffe und Munition nach der letzten Änderung stehen
const BAR_HOLD := 2.6
const HURT_SECONDS := 1.6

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
var ammo_panel: Control
var ammo_name: Label
var ammo_label: Label
var ammo_state: Label
var robbery_panel: UiProgress
var robbery_label: Label
var robbery_bar: ProgressBar
var edge_rect: ColorRect
var edge_mat: ShaderMaterial
var reticle: Control
var ring: Control
var charge_bar: ProgressBar
var ammo_view: AmmoView
var hurt: HurtArcs
var bar_panel: PanelContainer
var bar_row: HBoxContainer
var bar_slots: Dictionary = {}           # Waffe -> {panel, number, label}
var reticle_style := "cross"             # "cross" (Striche), "ring" (Schrot), "dot" (Nahkampf)
var _bar_key := ""
var _ticks: Array[ColorRect] = []
var _marker: Control
var _marker_t := 0.0
var _marker_big := false
var _kick := 0.0                          # Fadenkreuz nach einem Schuss (Punkte)
const MARKER_HIT := 0.26
const MARKER_KILL := 0.45
var _edge := 0.0
var _gap := 10.0
var blood_on := true
var reticle_on := false
var _ammo_fade: HudFade
var _bar_fade: HudFade
var _ammo_key := ""
var _lift := 0.0
var _bar_sel := ""


func setup(h: Hud) -> void:
	hud = h
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_edge()
	_build_reticle()
	_build_ammo()
	_build_bar()
	_build_robbery()
	hurt = HurtArcs.new()
	add_child(hurt)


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
		m.size = Vector2(11, 2.6)
		m.pivot_offset = m.size * 0.5
		m.rotation = deg_to_rad(45.0 + 90.0 * k)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_END
	v.add_theme_constant_override("separation", -2)
	ammo_panel = v
	ammo_view = AmmoView.new()
	ammo_name = UiStyle.text("PISTOLE", 17, UiStyle.DIM, UiStyle.F.NUM_MEDIUM)
	ammo_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label = UiStyle.text("12 / 36", 40, UiStyle.WHITE, UiStyle.F.NUM)
	ammo_label.self_modulate.a = 0.0                 # hält den Text, gezeichnet wird er in zwei Größen von `digits`
	var digits := Digits.new()
	digits.source = ammo_label
	digits.set_anchors_preset(Control.PRESET_FULL_RECT)
	ammo_label.add_child(digits)
	ammo_state = UiStyle.text("", 17, UiStyle.DIRTY, UiStyle.F.BOLD)
	ammo_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	charge_bar = Glass.bar(120, 6, UiStyle.DIRTY)
	charge_bar.visible = false
	for c in [ammo_view, ammo_name, ammo_label, ammo_state, charge_bar]:
		v.add_child(c)
	add_child(ammo_panel)
	ammo_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	ammo_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ammo_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ammo_panel.custom_minimum_size = Vector2(190, 0)
	ammo_panel.visible = false
	_ammo_fade = HudFade.new(ammo_panel, AMMO_HOLD)
	_ammo_fade.hide_when_gone = false
	_place_ammo()


## Ganz unten rechts, im Fahrzeug über dem Tacho.
func _place_ammo() -> void:
	var lift := hud.right_lift() if hud != null else UiStyle.MARGIN
	_lift = lift
	var m := ammo_panel.get_combined_minimum_size()
	ammo_panel.offset_right = -UiStyle.MARGIN
	ammo_panel.offset_left = -UiStyle.MARGIN - m.x
	ammo_panel.offset_bottom = -lift
	ammo_panel.offset_top = -lift - m.y
	_place_bar(lift + (m.y + 12.0 if ammo_panel.visible else 0.0))


## Die Leiste der Waffen sitzt über der Munition.
func _place_bar(lift: float) -> void:
	if bar_panel == null:
		return
	var m := bar_panel.get_combined_minimum_size()
	bar_panel.offset_right = -UiStyle.MARGIN
	bar_panel.offset_left = -UiStyle.MARGIN - m.x
	bar_panel.offset_bottom = -lift
	bar_panel.offset_top = -lift - m.y


func _build_bar() -> void:
	bar_panel = PanelContainer.new()
	bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	bar_row = HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 6)
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_panel.add_child(bar_row)
	add_child(bar_panel)
	bar_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	bar_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar_panel.visible = false
	_bar_fade = HudFade.new(bar_panel, BAR_HOLD)
	_bar_fade.hide_when_gone = false
	for id in WeaponDefs.ORDER:
		var slot := WeaponSlot.new(String(id), WeaponDefs.slot_of(String(id)))
		slot.visible = false
		bar_row.add_child(slot)
		bar_slots[String(id)] = {"panel": slot}


func _build_robbery() -> void:
	robbery_panel = UiProgress.new(300.0)
	robbery_label = robbery_panel.title
	robbery_bar = robbery_panel.bar
	add_child(robbery_panel)
	robbery_panel.pin_center(70.0)


# --- Zustand setzen ---

## Munitionsanzeige. `kind_text` ist die Munitionsart (steht unter der Zahl, solange kein Hinweis wie „Nachladen“ da ist);
## `melee` blendet die Zahl aus (Nahkampfwaffen haben keine Munition).
func set_ammo(drawn: bool, weapon_name: String, mag: int, reserve: int, state_text: String, kind_text := "", melee := false) -> void:
	ammo_panel.visible = drawn
	if not drawn:
		_ammo_key = ""
		_place_ammo()
		return
	# Auftrag 56: bei jeder Änderung und beim Zielen einblenden, sonst nach einer Weile ausblenden
	var key := "%s %d %d %s" % [weapon_name, mag, reserve, state_text]
	if key != _ammo_key:
		_ammo_key = key
		_ammo_fade.poke()
	ammo_name.text = weapon_name.to_upper()
	ammo_label.visible = not melee
	ammo_label.text = "%d / %d" % [mag, reserve]
	ammo_label.modulate = Color(1.0, 0.45, 0.4) if mag == 0 else Color.WHITE
	var shown := state_text if state_text != "" else kind_text
	ammo_state.text = shown
	ammo_state.visible = shown != ""
	ammo_state.add_theme_color_override("font_color", UiStyle.DIRTY if state_text != "" else UiStyle.DIM)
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
	if current != _bar_sel or (visible_now and not bar_panel.visible):
		_bar_sel = current
		_bar_fade.poke()
	ammo_view.weapon = current
	visible_now = visible_now and not WheelBalance.ENABLED       # Auftrag 56: Das Auswahlrad (Tab) zeigt den Besitz, die Leiste ist nur noch Ersatz
	var key := "%s|%s|%s" % [",".join(PackedStringArray(owned)), current, str(visible_now)]
	if key != _bar_key:
		_bar_key = key
		bar_panel.visible = visible_now and not owned.is_empty()
		for id in bar_slots:
			var slot: WeaponSlot = bar_slots[id]["panel"]
			slot.visible = owned.has(id)
			slot.selected = id == current
	_place_ammo()


func set_robbery(active: bool, progress := 0.0, text := "Kasse wird geleert") -> void:
	robbery_panel.visible = active
	if active:
		robbery_panel.show_value(text, progress, "", UiStyle.DIRTY)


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
	_gap = lerpf(4.0, 22.0, clampf(spread, 0.0, 1.0)) + _kick
	_layout_reticle()


## Roter Bildrand (nur mit Blut an). `strength` 0..1.
func hurt_edge(strength := 1.0) -> void:
	if not blood_on:
		return
	_edge = clampf(strength * CrimeBalance.BLOOD_VIGNETTE + _edge * 0.5, 0.0, 0.95)


## Zeigt mit einem roten Bogen um die Bildmitte, woher ein Treffer kam (Weltpunkt). Der Bogen dreht sich mit dem Blick.
func hurt_from(world: Vector3, strength := 1.0) -> void:
	hurt.add(world, clampf(strength, 0.35, 1.0))


## Trefferanzeige: weiß bei Treffer, rot bei einem Toten.
func hit_marker(kill: bool) -> void:
	_marker_big = kill or (_marker_big and _marker_t > 0.0)          # ein Toter bleibt rot, auch wenn die Salve weitergeht
	_marker_t = MARKER_KILL if _marker_big else MARKER_HIT
	_marker.visible = true
	for m in _marker.get_children():
		(m as ColorRect).color = UiStyle.DANGER if _marker_big else UiStyle.WHITE
	_step_marker(0.0)


## Die vier Striche springen nach außen und ziehen sich zusammen, dann verblassen sie.
func _step_marker(delta: float) -> void:
	_marker_t -= delta
	_marker.visible = _marker_t > 0.0
	if not _marker.visible:
		return
	var u := 1.0 - _marker_t / (MARKER_KILL if _marker_big else MARKER_HIT)
	var out := lerpf(17.0, 10.0, 1.0 - pow(1.0 - minf(u * 2.4, 1.0), 3.0)) * (1.25 if _marker_big else 1.0)
	_marker.modulate.a = 1.0 - smoothstep(0.55, 1.0, u)
	for k in _marker.get_child_count():
		var m := _marker.get_child(k) as ColorRect
		m.position = -m.pivot_offset + Vector2.from_angle(m.rotation) * out


## Ein Schuss reißt das Fadenkreuz auf (`strength` 1 = Pistole), es schließt sich schnell wieder.
func kick_reticle(strength: float) -> void:
	_kick = minf(_kick + 9.0 * strength, 22.0)


func edge_amount() -> float:
	return _edge


func _process(delta: float) -> void:
	var all := hud != null and (hud.show_all or (InputMap.has_action("hud_all") and Input.is_action_pressed("hud_all")))
	if ammo_panel.visible and hud != null and hud.right_lift() != _lift:
		_place_ammo()                                # der Tacho kam dazu oder ging weg
	_ammo_fade.keep = ammo_panel.visible and InputMap.has_action("block") and Input.is_action_pressed("block")
	_ammo_fade.tick(delta, all)
	if hud != null and hud.side > 0.0:
		ammo_panel.modulate.a = 0.0                  # das Handy ist offen und liegt genau hier
	_bar_fade.tick(delta, all)
	if _edge > 0.0:
		_edge = maxf(_edge - delta * 0.55, 0.0)
		edge_mat.set_shader_parameter("amount", _edge)
	edge_rect.visible = _edge > 0.01 and blood_on
	if _marker_t > 0.0:
		_step_marker(delta)
	if _kick > 0.0:
		_kick = _kick * exp(-11.0 * delta) if _kick > 0.1 else 0.0


## Magazin groß, Reserve klein daneben; der Text kommt aus `ammo_label` („12 / 36“).
class Digits extends Control:
	var source: Label
	var _shown := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		var key := "%s %s" % [source.text, source.modulate]
		if key != _shown:
			_shown = key
			queue_redraw()

	func _draw() -> void:
		var p := source.text.split(" / ")
		if p.size() < 2:
			return
		var y := size.y - 9.0
		UiStyle.draw_text(self, Vector2(size.x, y), p[1], 26, UiStyle.DIM, UiStyle.F.NUM_MEDIUM, HORIZONTAL_ALIGNMENT_RIGHT)
		var w := UiStyle.text_width(p[1], 26, UiStyle.F.NUM_MEDIUM)
		UiStyle.draw_text(self, Vector2(size.x - w - 9.0, y), p[0], 46, UiStyle.WHITE, UiStyle.F.NUM, HORIZONTAL_ALIGNMENT_RIGHT)


## Die gewählte Waffe als Silhouette.
class AmmoView extends Control:
	var weapon := "":
		set(v):
			if v != weapon:
				weapon = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(176, 62)

	func _draw() -> void:
		var s := HudIcons.shape(weapon)
		if s.is_empty():
			return
		var sz: Vector2 = s["size"]
		var k := minf(size.x / sz.x, size.y / maxf(sz.y, 0.01))
		var w := minf(sz.x * k, size.x) * (0.78 if weapon in ["pistol", "revolver"] else 1.0)
		HudIcons.draw_weapon(self, weapon, Rect2(size.x - w, 0, w, size.y - 4), UiStyle.WHITE)


## Ein Platz der Leiste: Ziffer und Silhouette, der gewählte hell mit einem Strich im Verlauf von Petrol zu Messing.
class WeaponSlot extends Control:
	var id := ""
	var number := 0
	var selected := false:
		set(v):
			if v != selected:
				selected = v
				queue_redraw()

	func _init(weapon: String, n: int) -> void:
		id = weapon
		number = n
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(76, 44)

	func _draw() -> void:
		var c := UiStyle.WHITE if selected else Color(1, 1, 1, 0.5)
		HudIcons.draw_weapon(self, id, Rect2(12, 4, size.x - 14, 30), c)
		UiStyle.draw_text(self, Vector2(0, 15), str(number), 15, c, UiStyle.F.NUM)
		if selected:
			for i in 12:
				var w := (size.x - 14.0) / 12.0
				draw_rect(Rect2(12 + i * w, 39, w + 0.5, 3), UiStyle.ramp(i / 11.0))


## Rote Bögen um die Bildmitte: aus welcher Richtung der Treffer kam.
class HurtArcs extends Control:
	var hits: Array = []                 # [{pos, left, strength}]

	func clear() -> void:
		hits.clear()
		queue_redraw()

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func add(world: Vector3, strength: float) -> void:
		for h in hits:
			if (h["pos"] as Vector3).distance_to(world) < 2.0:
				h["left"] = HURT_SECONDS
				h["strength"] = strength
				return
		hits.append({"pos": world, "left": HURT_SECONDS, "strength": strength})
		if hits.size() > 4:
			hits.pop_front()

	func _process(delta: float) -> void:
		if hits.is_empty():
			return
		for h in hits:
			h["left"] = float(h["left"]) - delta
		hits = hits.filter(func(h: Dictionary) -> bool: return float(h["left"]) > 0.0)
		queue_redraw()

	func _draw() -> void:
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var f := -cam.global_transform.basis.z
		var yaw := atan2(-f.x, -f.z)
		for h in hits:
			var d := MapMath.screen_dir(cam.global_position, yaw, h["pos"])
			var a := d.angle()
			var alpha: float = clampf(float(h["left"]) / 0.8, 0.0, 1.0) * float(h["strength"])
			var r := size.y * 0.2
			var pts := PackedVector2Array()
			var cols := PackedColorArray()
			var n := 16
			for i in n + 1:
				var t := float(i) / n * 2.0 - 1.0
				pts.append(size * 0.5 + Vector2.from_angle(a + t * 0.36) * (r + 15.0 * (1.0 - t * t)))
				cols.append(Color(UiStyle.DANGER, alpha * (1.0 - t * t)))
			for i in range(n, -1, -1):
				var t := float(i) / n * 2.0 - 1.0
				pts.append(size * 0.5 + Vector2.from_angle(a + t * 0.36) * r)
				cols.append(Color(UiStyle.DANGER, alpha * 0.5 * (1.0 - t * t)))
			draw_polygon(pts, cols)
