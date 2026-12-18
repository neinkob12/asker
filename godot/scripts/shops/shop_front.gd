class_name ShopFront
extends Node
## Die Läden von außen (Auftrag 55): Rollgitter mit Schild „Geschlossen“ vor der Tür, solange der Laden zu hat, und Eingangslicht
## am Abend, solange er offen ist. Gebaut wird nur in der Nähe des Spielers (`SHUTTER_RANGE`), höchstens `FRONT_LIGHT_MAX`
## Lichter gleichzeitig; alles hängt am ShopPlace (Kinder), kein Eingriff in die Weltgeometrie. Aktualisiert wird alle `FRONT_TICK`
## Sekunden, nicht jedes Bild.

var system: Node
var game: Node
var _t := 0.0
var _slat: ImageTexture = null
var lights_on := 0                       # Anzahl der Eingangslichter, die gerade leuchten (Prüfskript)
var shutters_up := 0                     # Anzahl der sichtbaren Rollgitter


func setup(sys: Node, g: Node) -> void:
	system = sys
	game = g


func _process(delta: float) -> void:
	if not (ShopBalance.CLOSING_ENABLED or ShopBalance.FRONT_LIGHTS_ENABLED) or game == null or game.player == null:
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = ShopBalance.FRONT_TICK
	update_all()


func update_all() -> void:
	var player_pos: Vector3 = game.player.global_position
	var hour := float(game.day_night.hour)
	var inside: bool = system.call("current_shop") != null
	var near: Array = []
	for p in system.call("all_shops"):
		var pl: ShopPlace = p
		var d := pl.global_position.distance_to(player_pos)
		if inside or d > ShopBalance.SHUTTER_RANGE:
			_hide(pl)
			continue
		near.append([d, pl])
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var lights := 0
	shutters_up = 0
	for e in near:
		var pl: ShopPlace = e[1]
		var open := bool(system.call("open_now", pl))
		_shutter(pl, not open and ShopBalance.CLOSING_ENABLED)
		var want_light := open and ShopBalance.FRONT_LIGHTS_ENABLED and lights < ShopBalance.FRONT_LIGHT_MAX and _evening(hour)
		if want_light:
			lights += 1
		_light(pl, want_light)
		_sign(pl, open and ShopBalance.FRONT_LIGHTS_ENABLED and _evening(hour))
	lights_on = lights


static func _evening(hour: float) -> bool:
	return hour >= ShopBalance.FRONT_LIGHT_FROM or hour < ShopBalance.FRONT_LIGHT_TO


func _hide(pl: ShopPlace) -> void:
	if pl.sign_plate != null:
		pl.sign_plate.visible = false
	if pl.shutter != null:
		pl.shutter.visible = false
	if pl.front_light != null:
		pl.front_light.visible = false


func _shutter(pl: ShopPlace, closed: bool) -> void:
	if not closed:
		if pl.shutter != null:
			pl.shutter.visible = false
		return
	if pl.shutter == null:
		var m := MeshInstance3D.new()
		m.name = "Rollgitter"
		var q := QuadMesh.new()
		q.size = ShopBalance.SHUTTER_SIZE
		m.mesh = q
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _texture()
		mat.uv1_scale = Vector3(1.0, ShopBalance.SHUTTER_SIZE.y / 0.1, 1.0)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.metallic = 0.45
		mat.roughness = 0.55
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pl.add_child(m)
		m.position = Vector3(0.0, ShopBalance.SHUTTER_SIZE.y / 2.0 - pl.global_position.y + _ground_y(pl), ShopBalance.SHUTTER_FRONT)
		pl.shutter = m
		var lab := Label3D.new()
		lab.name = "Schild"
		lab.font_size = 56
		lab.pixel_size = 0.0035
		lab.modulate = Color(1.0, 0.9, 0.6)
		lab.outline_size = 10
		lab.outline_modulate = Color(0.05, 0.05, 0.06)
		lab.position = Vector3(0.0, 0.0, 0.02)
		lab.double_sided = false
		m.add_child(lab)
		pl.closed_label = lab
	pl.shutter.visible = true
	shutters_up += 1
	var txt: String = system.call("closed_text_of", pl)
	if pl.closed_label != null and pl.closed_label.text != txt:
		pl.closed_label.text = txt.replace(", ", "\n")


## Leuchtschild über der Tür: abends und nachts leuchtet der Name des Ladens in der Farbe seiner Art.
func _sign(pl: ShopPlace, on: bool) -> void:
	if not on:
		if pl.sign_plate != null:
			pl.sign_plate.visible = false
		return
	if pl.sign_plate == null:
		var m := MeshInstance3D.new()
		m.name = "Leuchtschild"
		var b := BoxMesh.new()
		b.size = Vector3(ShopBalance.SIGN_SIZE.x, ShopBalance.SIGN_SIZE.y, 0.05)
		m.mesh = b
		var bg := Color(String(pl.kind_def["sign"]["bg"]))
		var mat := StandardMaterial3D.new()
		mat.albedo_color = bg.darkened(0.25)
		mat.emission_enabled = true
		mat.emission = bg
		mat.emission_energy_multiplier = ShopBalance.SIGN_GLOW
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pl.add_child(m)
		m.position = Vector3(0.0, ShopBalance.DOOR_BODY_SIZE.y / 2.0 + ShopBalance.SIGN_SIZE.y / 2.0 + 0.12, 0.12)
		var lab := Label3D.new()
		lab.text = pl.title
		lab.font_size = 48
		lab.pixel_size = 0.0028
		lab.modulate = Color(String(pl.kind_def["sign"].get("text", "#ffffff")))
		lab.shaded = false
		lab.outline_size = 6
		lab.outline_modulate = Color(0.0, 0.0, 0.0, 0.7)
		lab.position = Vector3(0.0, 0.0, 0.032)
		m.add_child(lab)
		pl.sign_plate = m
	pl.sign_plate.visible = true


func _ground_y(pl: ShopPlace) -> float:
	return pl.global_position.y - ShopBalance.DOOR_BODY_SIZE.y / 2.0


func _light(pl: ShopPlace, on: bool) -> void:
	if not on:
		if pl.front_light != null:
			pl.front_light.visible = false
		return
	if pl.front_light == null:
		var l := OmniLight3D.new()
		l.name = "Eingangslicht"
		l.light_color = Color(String(pl.kind_def["sign"]["bg"])).lerp(Color(1.0, 0.86, 0.62), 0.6)
		l.light_energy = ShopBalance.FRONT_LIGHT_ENERGY
		l.omni_range = ShopBalance.FRONT_LIGHT_RANGE
		l.shadow_enabled = false
		pl.add_child(l)
		l.position = Vector3(0.0, 1.15, 0.9)
		pl.front_light = l
	pl.front_light.visible = true


## Streifen eines Rollgitters: dunkle und helle Lamellen untereinander (eine kleine Textur, einmal gebaut).
func _texture() -> ImageTexture:
	if _slat != null:
		return _slat
	var img := Image.create(4, 16, false, Image.FORMAT_RGB8)
	for y in 16:
		var c := Color(0.52, 0.54, 0.57) if y % 8 < 6 else Color(0.2, 0.21, 0.23)
		for x in 4:
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	_slat = ImageTexture.create_from_image(img)
	return _slat
