class_name Wiese
extends RefCounted
## Materialien der Wiesen (Auftrag 67, docs/wiesen.md): Boden, Erde der Baumscheiben, Halme. Mit „Neue Grafik: aus“ oder `-- --wiese=0` trägt
## der Rasen den alten Boden-Shader, die Halme fehlen und die alten Büschel stehen wieder da.

const DIR := "res://assets/wiese/"
static var on := true
static var _old_tufts: Array[Node3D] = []
static var _leaf: Texture2D


static func dress(m: ShaderMaterial) -> void:
	m.set_shader_parameter("karte", load(DIR + "karte.png"))
	m.set_shader_parameter("farbe", load(DIR + "farbe.jpg"))
	m.set_shader_parameter("flaeche", load(DIR + "flaeche.jpg"))
	m.set_shader_parameter("herbst", WieseBalance.HERBST)


static func leaf_picture() -> Texture2D:
	if _leaf == null:
		_leaf = load(DIR + "blatt.png")
	return _leaf


## Alte Grasbüschel, die nur im alten Bild stehen.
static func keep_old(root: Node3D) -> void:
	_old_tufts.append(root)
	root.visible = not on


static func switch(v: bool) -> void:
	on = v and not OS.get_cmdline_user_args().has("--wiese=0")
	Mats.ground("lawn").shader = Mats.shader("wiese" if on else "ground")
	_old_tufts = _old_tufts.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	for n in _old_tufts:
		n.visible = not on


static func set_wind(strength: float) -> void:
	var d := WieseBalance.WIND_DIR.normalized()
	RenderingServer.global_shader_parameter_set("wind", Vector3(d.x, d.y, strength))
