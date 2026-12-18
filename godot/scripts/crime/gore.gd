class_name Gore
extends Node3D
## Blut, Einschüsse, Staub und Funken (Auftrag 54). Alles ist gedeckelt und wird wiederverwendet: höchstens
## `CrimeBalance.BLOOD_STAINS_MAX` Flecken und `BULLET_HOLES_MAX` Einschüsse (der älteste weicht zuerst), Teilchenquellen aus einem
## kleinen Vorrat. Flecken verblassen nach `STAIN_LIFETIME` über `STAIN_FADE` Sekunden (ein Tween je Fleck, keine Rechnung im Bild).
## `blood_on = false` heißt: keine Spritzer, keine Flecken, nichts Rotes. Staub, Funken und Einschüsse bleiben.

var blood_on := true:
	set(v):
		blood_on = v
		if not v:
			clear_blood()

var _stains: Array[MeshInstance3D] = []        # Ring: der nächste Platz ist `_stain_next`
var _stain_next := 0
var _holes: Array[MeshInstance3D] = []
var _hole_next := 0
var _stain_tex: Array[ImageTexture] = []
var _hole_tex: ImageTexture
var _stain_mesh: PlaneMesh
var _hole_mesh: PlaneMesh
var _hole_mat: StandardMaterial3D
var _fx := {}                                   # Art -> Array[CPUParticles3D]
var _fx_next := {}
var _rng := RandomNumberGenerator.new()
var _tweens := {}                               # Fleck -> Tween


func _init() -> void:
	name = "Gore"
	_rng.seed = 24601


func _ready() -> void:
	_stain_mesh = PlaneMesh.new()
	_stain_mesh.size = Vector2(1, 1)
	_hole_mesh = PlaneMesh.new()
	_hole_mesh.size = Vector2(0.085, 0.085)
	for i in 3:
		_stain_tex.append(_make_stain_texture(i))
	_hole_tex = _make_hole_texture()
	_hole_mat = StandardMaterial3D.new()
	_hole_mat.albedo_texture = _hole_tex
	_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hole_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hole_mat.roughness = 1.0
	_hole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX


# --- Texturen aus Zahlen ---

func _make_stain_texture(variant: int) -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 900 + variant * 31
	var ph1 := r.randf() * TAU
	var ph2 := r.randf() * TAU
	var drops: Array = []
	for k in 5:
		var a := r.randf() * TAU
		drops.append([cos(a) * r.randf_range(0.5, 0.8), sin(a) * r.randf_range(0.5, 0.8), r.randf_range(0.05, 0.11)])
	for y in n:
		for x in n:
			var u := (float(x) / (n - 1)) * 2.0 - 1.0
			var v := (float(y) / (n - 1)) * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			var ang := atan2(v, u)
			var edge := 0.5 + 0.12 * sin(3.0 * ang + ph1) + 0.07 * sin(7.0 * ang + ph2)
			var a := 1.0 - smoothstep(edge - 0.1, edge, d)
			for dr in drops:
				var dd := sqrt((u - float(dr[0])) ** 2 + (v - float(dr[1])) ** 2)
				a = maxf(a, 1.0 - smoothstep(float(dr[2]) * 0.6, float(dr[2]), dd))
			var shade := 0.85 + 0.15 * sin(d * 9.0 + ph2)
			img.set_pixel(x, y, Color(0.46 * shade, 0.02, 0.025, a * 0.94))
	return ImageTexture.create_from_image(img)


func _make_hole_texture() -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (float(x) / (n - 1)) * 2.0 - 1.0
			var v := (float(y) / (n - 1)) * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			var core := 1.0 - smoothstep(0.18, 0.3, d)             # dunkles Loch
			var ring := (1.0 - smoothstep(0.3, 0.9, d)) * 0.55      # abgeplatzter Rand
			var a := maxf(core, ring)
			var c := 0.03 if d < 0.3 else 0.22
			img.set_pixel(x, y, Color(c, c, c * 1.05, a))
	return ImageTexture.create_from_image(img)


# --- Flecken und Einschüsse ---

func stain_count() -> int:
	var n := 0
	for m in _stains:
		if m.visible:
			n += 1
	return n


func hole_count() -> int:
	var n := 0
	for m in _holes:
		if m.visible:
			n += 1
	return n


## Blutfleck unter einer Figur (für Zeitgeber: die Figur kann inzwischen gelöscht sein, dann passiert nichts).
func stain_under(body: Object, size := 0.7) -> void:
	if is_instance_valid(body) and is_inside_tree():
		stain_at((body as Node3D).global_position, size)


## Blutfleck auf dem Boden unter `pos` (ein Strahl nach unten sucht den Boden). `size` in m (Durchmesser). Gibt false zurück,
## wenn kein Blut gezeigt wird oder kein Boden da ist.
func stain_at(pos: Vector3, size := 0.7) -> bool:
	if not blood_on or not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.6, 0), pos + Vector3(0, -3.0, 0), 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	_place_stain(hit["position"], hit["normal"], size)
	return true


func _place_stain(ground: Vector3, normal: Vector3, size: float) -> void:
	var m: MeshInstance3D
	if _stains.size() < CrimeBalance.BLOOD_STAINS_MAX:
		m = MeshInstance3D.new()
		m.mesh = _stain_mesh
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_stains.append(m)
		_stain_next = _stains.size() % CrimeBalance.BLOOD_STAINS_MAX
	else:
		m = _stains[_stain_next]
		_stain_next = (_stain_next + 1) % CrimeBalance.BLOOD_STAINS_MAX
	if _tweens.has(m):
		(_tweens[m] as Tween).kill()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _stain_tex[_rng.randi() % _stain_tex.size()]
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.65                         # leicht feucht, aber ohne den Himmel zu spiegeln (sonst wirkt es lila)
	mat.metallic_specular = 0.25
	m.material_override = mat
	m.global_transform = Transform3D(_surface_basis(normal, _rng.randf() * TAU) * Basis.from_scale(Vector3(size, 1, size)),
			ground + normal * 0.014)
	m.visible = true
	var tw := create_tween()
	_tweens[m] = tw
	tw.tween_interval(CrimeBalance.STAIN_LIFETIME)
	tw.tween_property(mat, "albedo_color:a", 0.0, CrimeBalance.STAIN_FADE)
	tw.tween_callback(func() -> void:
		m.visible = false
		_tweens.erase(m))


## Einschussloch an der Stelle `pos` auf einer Fläche mit der Normalen `normal`.
func hole(pos: Vector3, normal: Vector3) -> void:
	var m: MeshInstance3D
	if _holes.size() < CrimeBalance.BULLET_HOLES_MAX:
		m = MeshInstance3D.new()
		m.mesh = _hole_mesh
		m.material_override = _hole_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_holes.append(m)
		_hole_next = _holes.size() % CrimeBalance.BULLET_HOLES_MAX
	else:
		m = _holes[_hole_next]
		_hole_next = (_hole_next + 1) % CrimeBalance.BULLET_HOLES_MAX
	m.global_transform = Transform3D(_surface_basis(normal, _rng.randf() * TAU), pos + normal * 0.006)
	m.visible = true


func _surface_basis(normal: Vector3, spin: float) -> Basis:
	var n := normal.normalized()
	var helper := Vector3.RIGHT if absf(n.y) > 0.9 else Vector3.UP
	var x := n.cross(helper).normalized()
	var z := x.cross(n).normalized()
	return Basis(n, spin) * Basis(x, n, z)


## Alles Rote weg (Blut ausgeschaltet).
func clear_blood() -> void:
	for m in _stains:
		if _tweens.has(m):
			(_tweens[m] as Tween).kill()
		m.visible = false
	_tweens.clear()


## Alles weg (neues Spiel).
func clear_all() -> void:
	clear_blood()
	for m in _holes:
		m.visible = false


# --- Teilchen ---

func _source(kind: String) -> CPUParticles3D:
	if not _fx.has(kind):
		var list: Array = []
		for i in CrimeBalance.EFFECT_POOL:
			var p := _make_source(kind)
			add_child(p)
			list.append(p)
		_fx[kind] = list
		_fx_next[kind] = 0
	var list2: Array = _fx[kind]
	var idx: int = _fx_next[kind]
	_fx_next[kind] = (idx + 1) % list2.size()
	return list2[idx]


func _make_source(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.95
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := SphereMesh.new()
	mesh.radial_segments = 4
	mesh.rings = 2
	match kind:
		"blood":
			p.amount = CrimeBalance.SPURT_PARTICLES
			p.lifetime = 0.55
			p.spread = 38.0
			p.initial_velocity_min = 1.6
			p.initial_velocity_max = 4.2
			p.gravity = Vector3(0, -9.0, 0)
			mesh.radius = 0.014
			mesh.height = 0.028
			mat.albedo_color = Color(0.5, 0.02, 0.03)
		"dust":
			p.amount = 10
			p.lifetime = 0.55
			p.spread = 60.0
			p.initial_velocity_min = 0.4
			p.initial_velocity_max = 1.3
			p.gravity = Vector3(0, -0.4, 0)
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.6
			mesh.radius = 0.03
			mesh.height = 0.06
			mat.albedo_color = Color(0.72, 0.7, 0.66, 0.55)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_:
			p.amount = 9
			p.lifetime = 0.28
			p.spread = 55.0
			p.initial_velocity_min = 2.5
			p.initial_velocity_max = 5.5
			p.gravity = Vector3(0, -8.0, 0)
			mesh.radius = 0.009
			mesh.height = 0.018
			mat.albedo_color = Color(1.0, 0.8, 0.35)
	mesh.material = mat
	p.mesh = mesh
	return p


func _burst(kind: String, pos: Vector3, dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var p := _source(kind)
	p.global_position = pos
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	p.restart()
	p.emitting = true


## Blutspritzer am Treffer: `dir` ist die Richtung, in die es spritzt.
func spurt(pos: Vector3, dir: Vector3) -> void:
	if blood_on:
		_burst("blood", pos, dir)


func dust(pos: Vector3, normal: Vector3) -> void:
	_burst("dust", pos + normal * 0.03, normal)


func sparks(pos: Vector3, normal: Vector3) -> void:
	_burst("sparks", pos + normal * 0.03, normal)
