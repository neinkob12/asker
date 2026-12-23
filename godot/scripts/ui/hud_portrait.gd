class_name HudPortrait
extends Control
## Brustbild einer Person in einem schrägen Feld (Auftrag 56, Strang hud), für Verhandeln, Einkauf, Handy und Mitteilungen. `look` kommt
## aus `PersonLook.roll`. Lebendig (`live`): Stimmungswechsel gleiten, die Augen blinzeln, nach `say()` bewegt sich kurz der Mund. Sonst
## entsteht je Person einmal ein Bild, das sich alle teilen (`_cache`).

const CACHE := 96                      # alle Kunden, Lieferanten und ein paar Stimmungen; wer hinausfällt, während er noch im Bild ist, würde weiß

var look: Dictionary = {}
var mood := 2:
	set(v):
		v = clampi(v, 0, 4)
		if v != mood:
			mood = v
			_bounce = 1.0
			if not live:
				queue_redraw()
var live := false
var slant := 0.12                     # Versatz der Oberkante als Anteil der Höhe
var round_shape := false              # rund (Profilbild im Handy)
var _shown := 2.0
var _bounce := 0.0
var _blink := 0.0
var _next_blink := 2.0
var _talk := 0.0
var _vp: SubViewport

static var _cache := {}                # Schlüssel -> SubViewport
static var _order: Array = []


class Canvas extends Node2D:
	var look: Dictionary
	var mood := 2.0
	var blink := 0.0
	var talk := 0.0

	func _draw() -> void:
		PortraitPaint.background(self, mood, Rect2(0, 0, 200, 200))
		PortraitPaint.paint(self, look, mood, blink, talk)


func _init(person: Dictionary, px := 116.0, alive := false) -> void:
	look = person
	live = alive
	custom_minimum_size = Vector2(px, px)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


static func _view(px: int, person: Dictionary) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = "Portrait"
	vp.size = Vector2i(px, px)
	vp.disable_3d = true
	vp.msaa_2d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var c := Canvas.new()
	c.look = person
	c.scale = Vector2.ONE * px / 200.0
	vp.add_child(c)
	return vp


func _ready() -> void:
	_shown = mood
	if live:
		_vp = _view(256, look)
		add_child(_vp)
		(_vp.get_child(0) as Canvas).mood = _shown
	set_process(live)


## Kurz sprechen (nach einem neuen Satz).
func say(text: String) -> void:
	_talk = clampf(text.length() * 0.035, 0.5, 2.2)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var c := _vp.get_child(0) as Canvas
	var before := [c.mood, c.blink, c.talk]
	_shown = lerpf(_shown, mood, 1.0 - exp(-delta * 9.0))
	if absf(_shown - mood) < 0.01:
		_shown = mood
	_next_blink -= delta
	if _next_blink <= 0.0:
		_next_blink = randf_range(2.2, 5.0)       # nur Bild, keine Spielregel
		_blink = 1.0
	_blink = maxf(_blink - delta * 6.0, 0.0)
	_talk = maxf(_talk - delta, 0.0)
	c.mood = _shown
	c.blink = sin(_blink * PI) if _blink > 0.0 else 0.0
	c.talk = absf(sin(_talk * 15.0)) * minf(_talk * 4.0, 1.0)
	if before != [c.mood, c.blink, c.talk]:
		c.queue_redraw()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _bounce > 0.0:
		_bounce = maxf(_bounce - delta * 3.5, 0.0)
		queue_redraw()


static func texture_of(person: Dictionary, m: int) -> Texture2D:
	var key := "%s|%d|%d" % [person["seed"], hash(person["outfit"]), m]
	var vp: Variant = _cache.get(key)
	if vp == null or not is_instance_valid(vp):
		vp = _view(128, person)
		((vp as SubViewport).get_child(0) as Canvas).mood = m
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(vp)
		_cache[key] = vp
		_order.append(key)
		while _order.size() > CACHE:
			var old: Variant = _cache.get(_order[0])
			_cache.erase(_order.pop_front())
			if is_instance_valid(old):
				(old as SubViewport).queue_free()
	return (vp as SubViewport).get_texture()


## Neue Farbwelt: die geteilten Bilder einmal neu malen.
static func recolor() -> void:
	for vp: Variant in _cache.values():
		if is_instance_valid(vp):
			_repaint(vp)


static func _repaint(vp: SubViewport) -> void:
	(vp.get_child(0) as Canvas).queue_redraw()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func look_changed() -> void:
	if live and _vp != null:
		_repaint(_vp)


func _draw() -> void:
	var tex: Texture2D = _vp.get_texture() if live and _vp != null else texture_of(look, mood)
	var r := Rect2(Vector2.ZERO, size)
	var pts := PackedVector2Array()
	if round_shape:
		for i in 40:
			pts.append(r.get_center() + Vector2.from_angle(TAU * i / 40.0) * r.size.x * 0.5)
	else:
		if _bounce > 0.0:
			r = r.grow(sin(_bounce * PI) * 3.0)
		var o := r.size.y * slant
		pts = PackedVector2Array([r.position + Vector2(o, 0), Vector2(r.end.x, r.position.y), Vector2(r.end.x - o, r.end.y), Vector2(r.position.x, r.end.y)])
	var uv := PackedVector2Array()
	for p in pts:
		uv.append((p - r.position) / r.size)
	var white := PackedColorArray([Color.WHITE])
	draw_polygon(pts, white, uv, tex)
	pts.append(pts[0])
	draw_polyline(pts, Color(UiStyle.INK, 0.7) if round_shape else Color(1, 1, 1, 0.9), 1.0 if round_shape else 2.0, true)


## Aussehen eines Kunden und eines Lieferanten: dieselbe Person wie die Figur auf der Straße.
static func customer(cid: int) -> Dictionary:
	return PersonLook.roll(Clients.look_seed(cid), "customer")


static func supplier(id: String) -> Dictionary:
	return PersonLook.roll(Suppliers.look_seed(id), "dealer" if id == "hein" else "civil")
