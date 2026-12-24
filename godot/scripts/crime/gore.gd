class_name Gore
extends Node3D
## Blut, Wunden, Einschüsse, Staub und Funken (Auftrag 54, ausgebaut in Auftrag 55, Strang „gore“). Alles ist gedeckelt und wird
## wiederverwendet: Jede Sorte hat einen Ring von Flächen (`GoreBalance.POOL_MAX`, der älteste weicht zuerst), ein einziger Takt
## (`advance`, alle `GoreBalance.TICK` s) rechnet Wachsen, Trocknen, Verblassen, Tropfen im Flug, Spuren und Fußabdrücke; keine
## Tweens, keine Rechnung im Bild. Alle Flächen teilen sich wenige Materialien (Farbe und Glanz je Fläche über Instanz-Parameter).
##
## Sorten (`kind`): `stain` Flecken am Boden, `drop` kleine Tropfen (gelandete Spritzer, Tropfspur), `puddle` Lachen (wachsen unter
## Verletzten und Toten, trocknen dunkel), `wall` Spritzer an Wänden und Scheiben, `vehicle` Blut auf Fahrzeugen (Kind des
## Fahrzeugs), `print` Fußabdrücke und Reifenspuren, `wound` Wundmasken auf Figuren (Kind eines Knochens).
## Stufen (`level`): 0 aus (nichts Rotes, keine Wundmasken), 1 wenig, 2 viel (Standard). `blood_on` ist `level > 0`.
## Ereignisse, die Gore hört: `ped_wounded` (von `Pedestrian.take_shot`), `vehicle_hit_ped` (von `impact`), `ped_wounds_cleared`.
## Ereignis, das Gore sendet: `player_bloody {amount}` (Hände des Spielers; `hands` baut den Hörer).

## Eine Fläche im Ring einer Sorte.
class Mark:
	var node: MeshInstance3D
	var kind := ""
	var tex := ""
	var active := false
	var age := 0.0
	var life := 70.0                    # so lange bleibt sie stehen, dann verblasst sie in `fade`
	var fade := 35.0
	var d0 := 0.1                       # Durchmesser am Anfang (m)
	var d1 := 0.1                       # Durchmesser am Ende des Wachsens
	var grow := 1.0                     # Dauer des Wachsens
	var grow_from := 0.0                # Alter, ab dem gewachsen wird (Lachen wachsen nach dem Tod weiter)
	var dry_time := 0.0                 # 0 = trocknet nicht
	var alpha := 0.94
	var origin := Vector3.ZERO          # Weltkoordinaten, oder im Raum des Elternknotens bei `local`
	var basis := Basis.IDENTITY         # Ausrichtung ohne Größe
	var local := false
	var owner_id := 0                   # Instanz-ID der Figur oder des Fahrzeugs, zu dem sie gehört (0 = keins)
	var size_now := 0.1
	var steady := false                 # nichts ändert sich mehr (spart die Rechnung)
	var darken := 1.0                   # Mal-Faktor für die Farbe (Durchnässung ist dunkler)

	func diameter() -> float:
		var u := clampf((age - grow_from) / maxf(grow, 0.001), 0.0, 1.0)
		return lerpf(d0, d1, u * u * (3.0 - 2.0 * u))


const LEVEL_OFF := GoreBalance.LEVEL_OFF
const LEVEL_FEW := GoreBalance.LEVEL_FEW
const LEVEL_MANY := GoreBalance.LEVEL_MANY

const SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
instance uniform vec4 tint : source_color = vec4(0.5, 0.02, 0.03, 1.0);
instance uniform float wet : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = tint.rgb * t.rgb;
	ALPHA = t.a * tint.a;
	ROUGHNESS = mix(0.92, 0.2, wet);
	SPECULAR = mix(0.2, 0.65, wet);
}
"""

var _level := GoreBalance.LEVEL_DEFAULT
var level: int:
	get:
		return _level
	set(v):
		set_level(v)
var blood_on: bool:
	get:
		return level > 0
	set(v):
		set_level(maxi(_level, GoreBalance.LEVEL_DEFAULT) if v else 0)

var _pools := {}                                # Sorte -> Array[Mark]
var _next := {}                                 # Sorte -> nächster Platz im Ring
var _textures := {}                             # Name -> ImageTexture
var _mats := {}                                 # Name -> ShaderMaterial
var _shader: Shader
var _plane: PlaneMesh
var _hole_mesh: PlaneMesh
var _hole_mat: StandardMaterial3D
var _holes: Array[MeshInstance3D] = []
var _hole_next := 0
var _fx := {}                                   # Art -> Array[CPUParticles3D]
var _fx_next := {}
var _rng := RandomNumberGenerator.new()
var _acc := 0.0
var _pending: Array = []                        # Tropfen im Flug: {t, pos, size}
var _victims := {}                              # Instanz-ID der Figur -> {ped, last, still, puddle, trail_acc, bleed_seen}
var _walkers := {}                              # Instanz-ID -> {last, blood, acc, side, node}
var _tracks := {}                               # Instanz-ID des Fahrzeugs -> {node, left, last}
var step_us := 0.0                              # Kosten des letzten Rechenschritts (Prüfskripte)
var phase_us := {}                              # … und seiner Teile: tropfen, opfer, spuren, flaechen
var steps := 0


func _init() -> void:
	name = "Gore"
	_rng.seed = GoreBalance.SEED


func _ready() -> void:
	_plane = PlaneMesh.new()
	_plane.size = Vector2(1, 1)
	_hole_mesh = PlaneMesh.new()
	_hole_mesh.size = Vector2(0.085, 0.085)
	_shader = Shader.new()
	_shader.code = SHADER
	for i in 3:
		_add_texture("stain%d" % i, _make_stain_texture(i))
	_add_texture("drop", _make_drop_texture())
	_add_texture("puddle", _make_puddle_texture())
	_add_texture("spray0", _make_spray_texture(0))
	_add_texture("spray1", _make_spray_texture(1))
	_add_texture("print", _make_print_texture())
	_add_texture("wound", _make_wound_texture())
	_add_texture("soak", _make_soak_texture())
	_hole_mat = StandardMaterial3D.new()
	_hole_mat.albedo_texture = _make_hole_texture()
	_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hole_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hole_mat.roughness = 1.0
	_hole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	Events.on("ped_wounded", _on_ped_wounded)
	Events.on("ped_wounds_cleared", _on_wounds_cleared)
	Events.on("player_washed", _on_player_washed)
	Events.on("vehicle_hit_ped", _on_vehicle_hit)


func _exit_tree() -> void:
	Events.off("ped_wounded", _on_ped_wounded)
	Events.off("ped_wounds_cleared", _on_wounds_cleared)
	Events.off("vehicle_hit_ped", _on_vehicle_hit)


func _process(delta: float) -> void:
	_acc += delta
	var n := 0
	while _acc >= GoreBalance.TICK and n < 3:
		_acc -= GoreBalance.TICK
		_step(GoreBalance.TICK)
		n += 1
	if n == 3:
		_acc = 0.0


## Rechnet `seconds` Spielzeit in Schritten (für Prüfskripte; im Spiel läuft das von selbst in `_process`).
func advance(seconds: float) -> void:
	var t := seconds
	while t > 0.0001:
		var dt := minf(t, GoreBalance.TICK)
		_step(dt)
		t -= dt


# --- Stufen ---

func level_name() -> String:
	return String(GoreBalance.LEVEL_NAMES[_level])


func set_level(v: int) -> void:
	var nv := clampi(v, 0, GoreBalance.LEVEL_NAMES.size() - 1)
	if nv == _level:
		return
	var lower := nv < _level
	_level = nv
	if lower:
		clear_blood()


func _scale() -> float:
	return float(GoreBalance.LEVEL_SCALE[_level])


func _size_scale() -> float:
	return float(GoreBalance.SPLASH_SIZE_SCALE[_level])


func _allowed(feature: String) -> bool:
	return GoreBalance.ENABLED and _level >= int(GoreBalance.MIN_LEVEL.get(feature, 1)) and _level > 0


# --- Texturen aus Zahlen ---

func _add_texture(id: String, t: ImageTexture) -> void:
	_textures[id] = t
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tex", t)
	_mats[id] = m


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
			img.set_pixel(x, y, Color(shade, shade, shade, a * 0.94))
	return ImageTexture.create_from_image(img)


func _make_drop_texture() -> ImageTexture:
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (float(x) / (n - 1)) * 2.0 - 1.0
			var v := (float(y) / (n - 1)) * 2.0 - 1.0
			var d := sqrt(u * u * 0.9 + v * v * 1.1)
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(0.55, 0.95, d)))
	return ImageTexture.create_from_image(img)


## Lache: glatter, leicht unregelmäßiger Rand, innen etwas heller (Glanz kommt aus dem Material).
func _make_puddle_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (float(x) / (n - 1)) * 2.0 - 1.0
			var v := (float(y) / (n - 1)) * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			var ang := atan2(v, u)
			var edge := 0.82 + 0.07 * sin(2.0 * ang + 0.7) + 0.05 * sin(5.0 * ang + 2.1) + 0.025 * sin(9.0 * ang)
			var a := 1.0 - smoothstep(edge - 0.07, edge, d)
			var shade := 0.82 + 0.18 * (1.0 - d)
			img.set_pixel(x, y, Color(shade, shade, shade, a * 0.96))
	return ImageTexture.create_from_image(img)


## Spritzer an einer senkrechten Fläche: Mitte mit Strahlen nach außen und Tropfspuren nach unten (+V ist unten).
func _make_spray_texture(variant: int) -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 4100 + variant * 17
	var rays: Array = []
	for k in 9:
		rays.append([r.randf() * TAU, r.randf_range(0.42, 0.85), r.randf_range(0.05, 0.1)])
	var runs: Array = []
	for k in 3:
		runs.append([r.randf_range(-0.35, 0.35), r.randf_range(0.35, 0.9), r.randf_range(0.035, 0.06)])
	for y in n:
		for x in n:
			var u := (float(x) / (n - 1)) * 2.0 - 1.0
			var v := (float(y) / (n - 1)) * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			var ang := atan2(v, u)
			var a := 1.0 - smoothstep(0.2, 0.34, d)
			for ray in rays:
				var da := absf(wrapf(ang - float(ray[0]), -PI, PI))
				var width := float(ray[2]) / maxf(d, 0.15)
				if d < float(ray[1]):
					a = maxf(a, (1.0 - smoothstep(width * 0.5, width, da)) * (1.0 - smoothstep(float(ray[1]) * 0.6, float(ray[1]), d)))
			for run in runs:
				if v > 0.0 and v < float(run[1]):
					a = maxf(a, 1.0 - smoothstep(float(run[2]) * 0.5, float(run[2]), absf(u - float(run[0]))))
			var shade := 0.9 + 0.1 * sin(d * 11.0)
			img.set_pixel(x, y, Color(shade, shade, shade, clampf(a, 0.0, 1.0) * 0.92))
	return ImageTexture.create_from_image(img)


## Schuhsohle: Ballen vorn (oben im Bild), Ferse hinten, dazwischen eine Lücke.
func _make_print_texture() -> ImageTexture:
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := (float(x) / (w - 1)) * 2.0 - 1.0
			var v := float(y) / (h - 1)
			var front := 1.0 - smoothstep(0.82, 1.0, sqrt((u / 0.92) ** 2 + ((v - 0.3) / 0.3) ** 2))
			var heel := 1.0 - smoothstep(0.8, 1.0, sqrt((u / 0.58) ** 2 + ((v - 0.84) / 0.15) ** 2))
			var a := maxf(front, heel) * 0.88
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Wunde: dunkles Loch mit ausgefranstem Rand.
func _make_wound_texture() -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (float(x) / (n - 1)) * 2.0 - 1.0
			var v := (float(y) / (n - 1)) * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			var ang := atan2(v, u)
			var edge := 0.62 + 0.14 * sin(5.0 * ang + 0.3) + 0.08 * sin(11.0 * ang)
			var a := 1.0 - smoothstep(edge - 0.18, edge, d)
			var shade := 0.45 + 0.55 * smoothstep(0.0, 0.7, d)
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	return ImageTexture.create_from_image(img)


## Durchnässte Kleidung: weicher, dunkler Fleck ohne scharfen Rand.
func _make_soak_texture() -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (float(x) / (n - 1)) * 2.0 - 1.0
			var v := (float(y) / (n - 1)) * 2.0 - 1.0
			var d := sqrt(u * u + v * v)
			img.set_pixel(x, y, Color(0.8, 0.8, 0.8, pow(1.0 - clampf(d, 0.0, 1.0), 1.6)))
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


# --- Ringe der Flächen ---

func _cap(kind: String) -> int:
	return maxi(1, int(round(float(GoreBalance.POOL_MAX[kind]) * _scale())))


## Zählt die sichtbaren Flächen einer Sorte (`stain`, `drop`, `puddle`, `wall`, `vehicle`, `print`, `wound`).
func count_of(kind: String) -> int:
	var n := 0
	for m in _list(kind):
		var mark: Mark = m
		if mark.active:
			n += 1
	return n


## Alle sichtbaren Blutflächen zusammen (ohne Einschüsse).
func mark_count() -> int:
	var n := 0
	for kind in GoreBalance.POOL_MAX:
		n += count_of(kind)
	return n


## Flecken am Boden (wie früher: `stain_count`).
func stain_count() -> int:
	return count_of("stain")


func hole_count() -> int:
	var n := 0
	for m in _holes:
		if m.visible:
			n += 1
	return n


func _list(kind: String) -> Array:
	if not _pools.has(kind):
		_pools[kind] = []
		_next[kind] = 0
	return _pools[kind]


func _new_node() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _plane
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	return m


## Holt den nächsten Platz im Ring der Sorte (der älteste wird überschrieben).
func _acquire(kind: String, tex: String) -> Mark:
	var list := _list(kind)
	var cap := _cap(kind)
	var mark: Mark
	if list.size() < cap:
		mark = Mark.new()
		mark.node = _new_node()
		add_child(mark.node)
		list.append(mark)
		_next[kind] = list.size() % cap
	else:
		var idx: int = int(_next[kind]) % mini(cap, list.size())
		mark = list[idx]
		_next[kind] = (idx + 1) % mini(cap, list.size())
		if not is_instance_valid(mark.node):
			mark.node = _new_node()
			add_child(mark.node)
	mark.kind = kind
	mark.tex = tex
	mark.active = true
	mark.age = 0.0
	mark.grow_from = 0.0
	mark.life = float(GoreBalance.LIFE[kind])
	mark.fade = float(GoreBalance.FADE[kind])
	mark.dry_time = GoreBalance.DRY_TIME
	mark.alpha = 0.94
	mark.local = false
	mark.owner_id = 0
	mark.steady = false
	mark.darken = 1.0
	mark.node.material_override = _mats[tex]
	mark.node.visibility_range_end = float(GoreBalance.VIS_RANGE[kind])
	mark.node.visibility_range_end_margin = 4.0
	mark.node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_set_parent(mark, self)
	return mark


func _set_parent(m: Mark, parent: Node) -> void:
	var cur := m.node.get_parent()
	if cur == parent:
		return
	if cur != null:
		cur.remove_child(m.node)
	parent.add_child(m.node)


## Stellt die Fläche hin: Mitte `origin`, Ausrichtung `bas` (Y = Normale), Durchmesser wächst von `d0` zu `d1` in `grow` s.
func _put(m: Mark, origin: Vector3, bas: Basis, d0: float, d1: float, grow: float) -> void:
	m.origin = origin
	m.basis = bas
	m.d0 = d0
	m.d1 = d1
	m.grow = grow
	_apply(m)
	m.node.visible = true


func _apply(m: Mark) -> void:
	var node := m.node
	if not is_instance_valid(node):
		return
	var dry := 0.0 if m.dry_time <= 0.0 else clampf(m.age / m.dry_time, 0.0, 1.0)
	var col := GoreBalance.COLOR_WET.lerp(GoreBalance.COLOR_DRY, dry) * m.darken
	var a := m.alpha
	if m.age > m.life:
		a *= 1.0 - clampf((m.age - m.life) / maxf(m.fade, 0.001), 0.0, 1.0)
	node.set_instance_shader_parameter("tint", Color(col.r, col.g, col.b, a))
	node.set_instance_shader_parameter("wet", 1.0 - dry)
	var d := m.diameter()
	m.size_now = d
	var xf := Transform3D(m.basis * Basis.from_scale(Vector3(d, 1.0, d)), m.origin)
	if m.local or not node.is_inside_tree():
		node.transform = xf
	else:
		node.global_transform = xf


func _hide(m: Mark) -> void:
	m.active = false
	if is_instance_valid(m.node):
		m.node.visible = false
		if m.local:
			_set_parent(m, self)
			m.local = false


## Ein Koordinatensystem, dessen Y die Normale ist; `spin` dreht um die Normale.
static func surface_basis(normal: Vector3, spin: float) -> Basis:
	var n := normal.normalized()
	var helper := Vector3.RIGHT if absf(n.y) > 0.9 else Vector3.UP
	var x := n.cross(helper).normalized()
	var z := x.cross(n).normalized()
	return Basis(n, spin) * Basis(x, n, z)


## Wie `surface_basis`, aber die Textur läuft nach unten (+V zeigt in die Schwerkraft): Tropfspuren an Wänden.
static func wall_basis(normal: Vector3) -> Basis:
	var n := normal.normalized()
	var down := Vector3.DOWN - n * n.dot(Vector3.DOWN)
	if down.length() < 0.05:
		return surface_basis(n, 0.0)
	var z := down.normalized()
	var x := n.cross(z).normalized()
	return Basis(x, n, z)


# --- Flecken und Einschüsse ---

## Blutfleck auf dem Boden unter `pos` (ein Strahl nach unten sucht den Boden). `size` in m (Durchmesser). Gibt false zurück,
## wenn kein Blut gezeigt wird oder kein Boden da ist.
func stain_at(pos: Vector3, size := 0.7) -> bool:
	if not blood_on or not is_inside_tree():
		return false
	var hit := _ray_down(pos + Vector3(0, 0.6, 0), 3.6)
	if hit.is_empty():
		return false
	var normal: Vector3 = hit["normal"]
	var m := _acquire("stain", "stain%d" % (_rng.randi() % 3))
	var d := size * _size_scale()
	_put(m, (hit["position"] as Vector3) + normal * 0.014, surface_basis(normal, _rng.randf() * TAU), d, d, 0.01)
	return true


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
	m.global_transform = Transform3D(surface_basis(normal, _rng.randf() * TAU), pos + normal * 0.006)
	m.visible = true


func _ray_down(from: Vector3, length: float) -> Dictionary:
	if not is_inside_tree():
		return {}
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -length, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q)


## Alles Rote weg (Blut ausgeschaltet oder weniger gestellt): Flächen, Tropfen im Flug, Spuren, Wundmasken.
func clear_blood() -> void:
	for kind in _pools:
		for m in _pools[kind]:
			var mark: Mark = m
			if mark.active or mark.local:
				_hide(mark)
	_pending.clear()
	_victims.clear()
	_walkers.clear()
	_tracks.clear()


## Alles weg (neues Spiel).
func clear_all() -> void:
	clear_blood()
	for m in _holes:
		m.visible = false


# --- Spritzer ---

## Blutspritzer am Treffer: `dir` ist die Richtung, in die es spritzt. `amount` 1 = ein Pistolentreffer (bis 1,6).
## Teilchen, Tropfen, die als kleine Flecken landen, und ein Spritzer an einer Fläche dahinter (Wand, Auto, Scheibe).
func spurt(pos: Vector3, dir: Vector3, amount := 1.0) -> void:
	if not blood_on:
		return
	_burst("blood", pos, dir)
	if not GoreBalance.ENABLED or not is_inside_tree():
		return
	if _allowed("drops"):
		_throw_drops(pos, dir, amount)
	if _allowed("walls"):
		_wall_splash(pos, dir, amount)


## Spritzer in einem Fahrzeug (Auftrag 67): nur die Teilchen; Tropfen und Wandflecken suchten sonst die Straße unter dem Wagen.
func spurt_in(pos: Vector3, dir: Vector3) -> void:
	if blood_on:
		_burst("blood", pos, dir)


## Fleck, der an `node` hängt und mitfährt (Weltpunkt und Normale), etwa im Wagen der Bahn.
func stain_on(node: Node3D, pos: Vector3, normal: Vector3, size: float) -> void:
	if blood_on and node != null and is_instance_valid(node):
		_blood_on_vehicle(node, pos, normal, size * _size_scale(), "puddle" if normal.y > 0.8 and _mats.has("puddle") else "")


func _throw_drops(pos: Vector3, dir: Vector3, amount: float) -> void:
	var n := int(round(float(GoreBalance.DROPS_PER_SPURT) * _scale() * clampf(amount, 0.3, 1.6)))
	if n <= 0:
		return
	var hit := _ray_down(pos + Vector3(0, 0.1, 0), 4.5)
	if hit.is_empty():
		return
	var gy: float = (hit["position"] as Vector3).y
	var base := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	for i in n:
		if _pending.size() >= GoreBalance.PENDING_MAX:
			return
		var v := (base + Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.4, 0.8), _rng.randf_range(-1.0, 1.0)) * GoreBalance.DROP_CONE).normalized()
		v *= _rng.randf_range(GoreBalance.DROP_SPEED_MIN, GoreBalance.DROP_SPEED_MAX)
		var h := maxf(pos.y - gy, 0.0)
		var disc := v.y * v.y + 2.0 * 9.0 * h
		var t := (v.y + sqrt(disc)) / 9.0
		var land := Vector3(pos.x + v.x * t, gy, pos.z + v.z * t)
		if Vector2(land.x - pos.x, land.z - pos.z).length() > 6.0:
			continue
		_pending.append({"t": t, "pos": land, "size": _rng.randf_range(GoreBalance.DROP_SIZE_MIN, GoreBalance.DROP_SIZE_MAX)})


func _land_drop(e: Dictionary) -> void:
	var p: Vector3 = e["pos"]
	var hit := _ray_down(p + Vector3(0, 0.8, 0), 2.2)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var m := _acquire("drop", "drop")
	var d := float(e["size"]) * _size_scale()
	_put(m, (hit["position"] as Vector3) + normal * (0.011 + _rng.randf() * 0.004), surface_basis(normal, _rng.randf() * TAU), d * 0.4, d, 0.12)


## Spritzer an einer Fläche hinter dem Treffer. Fahrzeuge tragen den Fleck mit (Kind des Fahrzeugs).
func _wall_splash(pos: Vector3, dir: Vector3, amount: float) -> void:
	if _rng.randf() > GoreBalance.WALL_SPLASH_CHANCE:
		return
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var q := PhysicsRayQueryParameters3D.create(pos, pos + d * GoreBalance.WALL_SPLASH_RANGE, 1 | 4)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var n: Vector3 = hit["normal"]
	if n.dot(-d) < GoreBalance.WALL_MIN_FACING or n.y > 0.85 or n.y < -0.5:
		return
	var col := hit["collider"] as Node3D
	var on_vehicle: bool = col is CollisionObject3D and (((col as CollisionObject3D).collision_layer & 4) != 0)
	var size := GoreBalance.WALL_SPLASH_SIZE * (0.6 + 0.4 * clampf(amount, 0.0, 1.5)) * _size_scale()
	var p: Vector3 = (hit["position"] as Vector3) + n * 0.01
	if on_vehicle:
		_blood_on_vehicle(col, p, n, size)
		return
	var m := _acquire("wall", "spray%d" % (_rng.randi() % 2))
	_put(m, p, wall_basis(n), size * 0.6, size, 0.18)


## Fleck an einem Fahrzeug (Weltpunkt `p`, Normale `n` nach außen). Jedes Fahrzeug trägt höchstens
## `GoreBalance.VEHICLE_BLOOD_PER_CAR` Flecken (der älteste weicht).
func _blood_on_vehicle(v: Node3D, p: Vector3, n: Vector3, size: float, tex := "") -> void:
	if not _allowed("vehicle") or v == null:
		return
	var id := v.get_instance_id()
	var mine: Array = []
	for m in _list("vehicle"):
		var mk: Mark = m
		if mk.active and mk.owner_id == id and is_instance_valid(mk.node):
			mine.append(mk)
	var use := tex if tex != "" else "spray%d" % (_rng.randi() % 2)
	var m2: Mark
	if mine.size() >= GoreBalance.VEHICLE_BLOOD_PER_CAR:
		m2 = mine[0]
		for mk in mine:
			if (mk as Mark).age > m2.age:
				m2 = mk
	else:
		m2 = _acquire("vehicle", use)
	m2.tex = use
	m2.node.material_override = _mats[use]
	m2.age = 0.0
	m2.active = true
	m2.owner_id = id
	m2.local = true
	m2.steady = false
	_set_parent(m2, v)
	var inv := v.global_transform.affine_inverse()
	var ln := (inv.basis * n).normalized()
	_put(m2, inv * p + ln * 0.004, wall_basis(ln) if absf(ln.y) < 0.8 else surface_basis(ln, _rng.randf() * TAU), size * 0.6, size, 0.2)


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


func dust(pos: Vector3, normal: Vector3) -> void:
	_burst("dust", pos + normal * 0.03, normal)


func sparks(pos: Vector3, normal: Vector3) -> void:
	_burst("sparks", pos + normal * 0.03, normal)


# --- Wunden an der Figur ---

## Wundmaske auf der Haut: `site` kommt von `WoundSite.find` (Teil, Knochen, Stelle und Normale im Knochenraum), `severity` 0 bis 1.
## Dazu bei „viel“ ein durchnässter Fleck in der Kleidung. Jede Figur trägt höchstens `WOUNDS_PER_PED` Wunden.
func add_wound(ped: Node3D, site: Dictionary, severity: float) -> bool:
	if not _allowed("wounds") or site.is_empty() or not is_instance_valid(ped):
		return false
	var sk := ped.get("skeleton") as Skeleton3D
	if sk == null:
		return false
	var att := _attachment(ped, sk, String(site["bone"]))
	var list: Array = ped.get_meta("gore_wounds", []) if ped.has_meta("gore_wounds") else []
	var pid := ped.get_instance_id()
	while list.size() >= GoreBalance.WOUNDS_PER_PED * 2:
		_drop_wound(list.pop_front() as Mark, pid)
		if not list.is_empty():
			_drop_wound(list.pop_front() as Mark, pid)
	var ln: Vector3 = site["lnormal"]
	var origin: Vector3 = site["lpos"]
	var sev := clampf(severity, 0.0, 1.0)
	var d := lerpf(GoreBalance.WOUND_SIZE_MIN, GoreBalance.WOUND_SIZE_MAX, sev) * _size_scale()
	var core := _acquire("wound", "wound")
	core.local = true
	core.owner_id = ped.get_instance_id()
	core.dry_time = GoreBalance.DRY_TIME * 2.0
	_set_parent(core, att)
	_put(core, origin + ln * 0.004, surface_basis(ln, _rng.randf() * TAU), d * 0.5, d, 0.6)
	list.append(core)
	if _allowed("soak"):
		var soak := _acquire("wound", "soak")
		soak.local = true
		soak.owner_id = ped.get_instance_id()
		soak.alpha = 0.6
		soak.darken = 0.55
		soak.dry_time = GoreBalance.DRY_TIME * 3.0
		_set_parent(soak, att)
		_put(soak, origin + ln * 0.002, surface_basis(ln, _rng.randf() * TAU), GoreBalance.SOAK_SIZE * 0.3, GoreBalance.SOAK_SIZE * (0.7 + 0.5 * sev), GoreBalance.SOAK_GROW_TIME)
		list.append(soak)
	else:
		list.append(core)           # gleiche Länge der Paare, der Doppelte wird beim Aufräumen übersprungen
	ped.set_meta("gore_wounds", list)
	return true


func _drop_wound(m: Mark, ped_id: int) -> void:
	if m != null and m.active and m.owner_id == ped_id:
		_hide(m)


func _attachment(ped: Node3D, sk: Skeleton3D, bone: String) -> BoneAttachment3D:
	var atts: Dictionary = ped.get_meta("gore_att", {}) if ped.has_meta("gore_att") else {}
	if atts.has(bone) and is_instance_valid(atts[bone]):
		return atts[bone]
	var a := BoneAttachment3D.new()
	a.name = "Wunde_" + bone.replace(".", "_")
	a.bone_name = bone
	sk.add_child(a)
	atts[bone] = a
	ped.set_meta("gore_att", atts)
	return a


func wound_marks_of(ped: Node) -> int:
	var n := 0
	if ped.has_meta("gore_wounds"):
		var seen := {}
		for m in (ped.get_meta("gore_wounds") as Array):
			var mk: Mark = m
			if mk != null and mk.active and not seen.has(mk):
				seen[mk] = true
				n += 1
	return n


func _remove_wounds(ped: Node) -> void:
	if ped.has_meta("gore_wounds"):
		for m in (ped.get_meta("gore_wounds") as Array):
			_drop_wound(m as Mark, ped.get_instance_id())
		ped.remove_meta("gore_wounds")


## Auftrag 56 (`home`): geduscht, der Spieler hinterlässt keine blutigen Spuren mehr.
func _on_player_washed(_d: Dictionary) -> void:
	var pl: Node = get_tree().get_first_node_in_group("player")
	if pl != null and _walkers.has(pl.get_instance_id()):
		(_walkers[pl.get_instance_id()] as Dictionary)["blood"] = 0.0


func _on_wounds_cleared(d: Dictionary) -> void:
	var ped := d.get("ped") as Node
	if ped == null or not is_instance_valid(ped):
		return
	_remove_wounds(ped)
	_victims.erase(ped.get_instance_id())


## Ein Treffer an einer Figur (von `Pedestrian.take_shot`): Wundmaske, Opfer-Liste (Lache, Tropfspur), Blut an den Händen.
func _on_ped_wounded(d: Dictionary) -> void:
	if not blood_on or not GoreBalance.ENABLED:
		return
	var ped := d.get("ped") as Node3D
	if ped == null or not is_instance_valid(ped):
		return
	var sev := float(d.get("severity", 0.5))
	var site: Dictionary = d.get("site", {})
	if not site.is_empty():
		add_wound(ped, site, sev)
	_victims[ped.get_instance_id()] = _victims.get(ped.get_instance_id(), {"ped": ped, "last": ped.global_position, "still": 0.0, "puddle": null, "trail_acc": 0.0})
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		var near := player.global_position.distance_to(ped.global_position) <= GoreBalance.PLAYER_BLOODY_SHOT_NEAR
		var amount := 0.0
		if bool(d.get("melee", false)):
			amount = GoreBalance.PLAYER_BLOODY_PUNCH
		elif near:
			amount = GoreBalance.PLAYER_BLOODY_SHOT
		if amount > 0.0:
			Events.send("player_bloody", {"amount": amount})


# --- Fahrzeuge ---

func _on_vehicle_hit(d: Dictionary) -> void:
	if not _allowed("vehicle") or not GoreBalance.ENABLED:
		return
	var speed := float(d.get("speed", 0.0))
	var overrun := bool(d.get("overrun", false))
	if speed < 3.0 and not overrun:
		return
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	var v := _nearest_vehicle(pos)
	if v == null:
		return
	var amount := clampf(float(d.get("damage", 30.0)) / 55.0, 0.3, 1.5)
	_vehicle_splatter(v, pos, speed, amount, overrun)
	if overrun:
		_tracks[v.get_instance_id()] = {"node": v, "left": 18.0, "last": v.global_position}


func _nearest_vehicle(pos: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := 6.0
	for group in ["vehicles", "traffic_vehicles", "trams"]:
		for n in get_tree().get_nodes_in_group(group):
			var v := n as Node3D
			if v == null or not is_instance_valid(v):
				continue
			var dist := v.global_position.distance_to(pos)
			if dist < best_d:
				best_d = dist
				best = v
	return best


## Blut vorn am Fahrzeug: Stoßfläche, Haube und bei hohem Tempo die Scheibe (Orte aus dem Umriss der Karosserie).
func _vehicle_splatter(v: Node3D, pos: Vector3, speed: float, amount: float, overrun: bool) -> void:
	var box := _local_aabb(v)
	var c := box.get_center()
	var h := box.size * 0.5
	var lp := v.to_local(pos)
	var rel := Vector2((lp.x - c.x) / maxf(h.x, 0.2), (lp.z - c.z) / maxf(h.z, 0.2))
	var face := Vector3(signf(rel.x), 0, 0) if absf(rel.x) > absf(rel.y) else Vector3(0, 0, signf(rel.y))
	if face == Vector3.ZERO:
		face = Vector3(0, 0, 1)
	var sc := _size_scale()
	var xf := v.global_transform
	var low := box.position.y + box.size.y * 0.32
	var sideways := Vector3(face.z, 0, face.x)             # Richtung quer zur Stoßfläche
	var edge := c + Vector3(face.x * h.x, 0, face.z * h.z)
	var jitter := _rng.randf_range(-0.35, 0.35)
	var p_bumper := Vector3(edge.x, low, edge.z) + sideways * jitter
	_blood_on_vehicle(v, xf * p_bumper, (xf.basis * face).normalized(), (0.3 + 0.2 * amount) * sc)
	if speed >= 5.0 or overrun:
		var hood := Vector3(edge.x, box.position.y + box.size.y * 0.55, edge.z) - face * 0.6 + sideways * -jitter
		_blood_on_vehicle(v, xf * hood, (xf.basis * Vector3.UP).normalized(), (0.4 + 0.25 * amount) * sc, "stain%d" % (_rng.randi() % 3))
	if speed >= 8.0:
		var glass := Vector3(edge.x, box.position.y + box.size.y * 0.8, edge.z) - face * 1.15 + sideways * jitter * 0.6
		var gn := (face * 0.55 + Vector3.UP * 0.85).normalized()
		_blood_on_vehicle(v, xf * glass, (xf.basis * gn).normalized(), (0.38 + 0.2 * amount) * sc)


## Umriss eines Fahrzeugs im eigenen Raum (aus den Netzen darunter, ohne unsere eigenen Flächen).
func _local_aabb(v: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var inv := v.global_transform.affine_inverse()
	var count := 0
	for n in v.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh == _plane or mi.get_parent() is BoneAttachment3D:
			continue
		count += 1
		if count > 30:
			break
		var a := (inv * mi.global_transform) * mi.mesh.get_aabb()
		box = a if first else box.merge(a)
		first = false
	if first or box.size.length() < 0.5:
		return AABB(Vector3(-0.9, 0.0, -2.1), Vector3(1.8, 1.4, 4.2))
	return box


# --- Der Takt ---

func _step(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	# Tropfen im Flug
	var i := 0
	var landed := 0
	while i < _pending.size():
		var e: Dictionary = _pending[i]
		e["t"] = float(e["t"]) - dt
		if float(e["t"]) <= 0.0 and landed < GoreBalance.LAND_PER_TICK:
			_pending.remove_at(i)
			landed += 1
			if blood_on:
				_land_drop(e)
		else:
			i += 1
	var t1 := Time.get_ticks_usec()
	_tick_victims(dt)
	var t2 := Time.get_ticks_usec()
	_tick_tracks(dt)
	_tick_walkers(dt)
	var t3 := Time.get_ticks_usec()
	# Alter, Wachsen, Trocknen, Verblassen
	for kind in _pools:
		for m in _pools[kind]:
			var mk: Mark = m
			if not mk.active:
				continue
			if not is_instance_valid(mk.node):
				mk.active = false
				continue
			mk.age += dt
			if mk.age > mk.life + mk.fade:
				_hide(mk)
				continue
			var fast := mk.age < mk.grow_from + mk.grow or mk.age > mk.life          # Wachsen und Verblassen: jeder Schritt
			var slow := mk.dry_time > 0.0 and mk.age < mk.dry_time + dt           # Trocknen: zweimal je Sekunde reicht
			if fast or (slow and int(mk.age * 2.0) != int((mk.age - dt) * 2.0)) or not mk.steady:
				_apply(mk)
				mk.steady = not (fast or slow)
	steps += 1
	var t4 := Time.get_ticks_usec()
	step_us = float(t4 - t0)
	phase_us = {"tropfen": t1 - t0, "opfer": t2 - t1, "spuren": t3 - t2, "flaechen": t4 - t3}


# --- Lachen und Tropfspur unter Verletzten ---

func _tick_victims(dt: float) -> void:
	if _victims.is_empty() or not blood_on:
		return
	for id in _victims.keys():
		var v: Dictionary = _victims[id]
		var ped_ref: Variant = v["ped"]
		if ped_ref == null or not is_instance_valid(ped_ref):
			_victims.erase(id)          # die Figur ist schon freigegeben (nie ein freigegebenes Objekt umwandeln)
			continue
		var ped := ped_ref as Pedestrian
		if ped == null or ped.wound_parts.is_empty():
			_victims.erase(id)
			continue
		var pos := _lies_at(ped)
		var moved := Vector2(pos.x - (v["last"] as Vector3).x, pos.z - (v["last"] as Vector3).z).length()
		v["last"] = pos
		var lying := ped.state in [Pedestrian.State.KO, Pedestrian.State.DEAD, Pedestrian.State.RAGDOLL]
		var speed := moved / maxf(dt, 0.001)
		var bleeding := ped.bleeding or ped.dead
		if lying and speed < GoreBalance.PUDDLE_STILL_SPEED and not ped.crawling:
			v["still"] = float(v["still"]) + dt
		else:
			v["still"] = 0.0
		if ped.bleeding and not ped.dead and ped.state != Pedestrian.State.RAGDOLL and _allowed("trail"):
			# Spur: Läufer tropfen, Kriechende schmieren
			v["trail_acc"] = float(v["trail_acc"]) + moved
			var step := GoreBalance.TRAIL_STEP_CRAWL if ped.crawling else GoreBalance.TRAIL_STEP
			if float(v["trail_acc"]) >= step:
				v["trail_acc"] = 0.0
				_trail_drop(pos, GoreBalance.TRAIL_SIZE * (1.6 if ped.crawling else 1.0))
		if bleeding and _allowed("puddle") and (float(v["still"]) >= GoreBalance.PUDDLE_STILL_TIME or (ped.crawling and ped.state == Pedestrian.State.KO and speed < 0.05)):
			_feed_puddle(v, ped)
		elif ped.dead and v["puddle"] != null:
			_feed_puddle(v, ped)


func _trail_drop(pos: Vector3, size: float) -> void:
	var hit := _ray_down(pos + Vector3(0, 0.5, 0), 2.0)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var m := _acquire("drop", "drop")
	var d := size * _size_scale() * _rng.randf_range(0.8, 1.2)
	_put(m, (hit["position"] as Vector3) + normal * (0.011 + _rng.randf() * 0.004), surface_basis(normal, _rng.randf() * TAU), d * 0.5, d, 0.1)


## Wo der Körper wirklich ist: Solange er fällt, bleibt der Knoten der Figur dort stehen, wo sie stand (Auftrag 65: die Lache lag daneben).
static func _lies_at(ped: Pedestrian) -> Vector3:
	return ped._hips_world() if ped.state == Pedestrian.State.RAGDOLL else ped.global_position


## Legt eine Lache unter die Figur oder lässt die vorhandene weiter wachsen (Toter: größerer Endradius).
func _feed_puddle(v: Dictionary, ped: Pedestrian) -> void:
	var want_r := (GoreBalance.PUDDLE_R_DEAD if ped.dead else GoreBalance.PUDDLE_R_WOUNDED) * _size_scale()
	var m: Mark = v["puddle"] as Mark if v["puddle"] != null else null
	if m != null and (not m.active or m.owner_id != ped.get_instance_id()):
		m = null
		v["puddle"] = null
	if m == null and bool(v.get("puddled", false)):
		return                                      # eine Lache je Opfer; ist sie verblasst, kommt keine neue
	if m == null:
		var hit := _ray_down(_lies_at(ped) + Vector3(0, 0.6, 0), 3.0)
		if hit.is_empty():
			return
		var normal: Vector3 = hit["normal"]
		m = _acquire("puddle", "puddle")
		m.owner_id = ped.get_instance_id()
		_put(m, (hit["position"] as Vector3) + normal * (0.009 + float(_victims.size() % 5) * 0.0006), surface_basis(normal, _rng.randf() * TAU), GoreBalance.PUDDLE_START_R * 2.0, want_r * 2.0, GoreBalance.PUDDLE_GROW_TIME)
		v["puddle"] = m
		v["puddled"] = true
	elif m.d1 < want_r * 2.0 - 0.001:
		# Toter: weiter wachsen vom jetzigen Durchmesser aus
		m.d0 = m.diameter()
		m.grow_from = m.age
		m.d1 = want_r * 2.0
		m.grow = GoreBalance.PUDDLE_GROW_TIME
		m.steady = false
		m.life = maxf(m.life, m.age + float(GoreBalance.LIFE["puddle"]))


# --- Reifenspuren ---

func _tick_tracks(_dt: float) -> void:
	if _tracks.is_empty() or not _allowed("prints"):
		return
	for id in _tracks.keys():
		var track: Dictionary = _tracks[id]
		var v_ref: Variant = track["node"]
		if v_ref == null or not is_instance_valid(v_ref):
			_tracks.erase(id)
			continue
		var v := v_ref as Node3D
		var p := v.global_position
		var last: Vector3 = track["last"]
		var d := Vector2(p.x - last.x, p.z - last.z).length()
		if d < 0.9:
			continue
		var dirv := Vector3(p.x - last.x, 0, p.z - last.z).normalized()
		track["left"] = float(track["left"]) - d
		track["last"] = p
		if float(track["left"]) <= 0.0:
			_tracks.erase(id)
			continue
		var fade := clampf(float(track["left"]) / 18.0, 0.2, 1.0)
		var side := Vector3(-dirv.z, 0, dirv.x)
		for s in [-0.75, 0.75]:
			var hit := _ray_down(p + side * float(s) + Vector3(0, 0.7, 0), 2.5)
			if hit.is_empty():
				continue
			var normal: Vector3 = hit["normal"]
			var m := _acquire("print", "drop")
			m.alpha = 0.7 * fade
			m.life *= 0.7
			var bas := _heading_basis(normal, dirv)
			_put(m, (hit["position"] as Vector3) + normal * 0.012, bas * Basis.from_scale(Vector3(0.5, 1.0, 1.7)), 0.2, 0.2, 0.01)


## Ausrichtung auf dem Boden: Y = Normale, −Z = `heading` (Blickrichtung des Abdrucks).
static func _heading_basis(normal: Vector3, heading: Vector3) -> Basis:
	var n := normal.normalized()
	var z := (-heading + n * n.dot(heading)).normalized()
	if z.length() < 0.1:
		return surface_basis(n, 0.0)
	var x := n.cross(z).normalized()
	return Basis(x, n, z)


# --- Fußabdrücke in Blut ---

func _tick_walkers(dt: float) -> void:
	if not _allowed("prints") or not is_inside_tree():
		return
	# Frisches Blut am Boden (Flecken, Tropfen, Lachen)
	var fresh: Array = []
	for kind in ["puddle", "stain", "drop"]:
		for m in _list(kind):
			var mk: Mark = m
			if mk.active and mk.age < GoreBalance.PRINT_FRESH_MAX_AGE and not mk.local and mk.size_now >= 0.1:
				fresh.append(mk)
	var carrying := false
	for id in _walkers:
		if float((_walkers[id] as Dictionary)["blood"]) > 0.0:
			carrying = true
			break
	if fresh.is_empty() and not carrying:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var list: Array = []
	if player != null:
		list.append(player)
		var near: Array = []
		for n in get_tree().get_nodes_in_group("pedestrians"):
			var p := n as Pedestrian
			if p == null or p.dead or p.state in [Pedestrian.State.KO, Pedestrian.State.DEAD, Pedestrian.State.RAGDOLL, Pedestrian.State.STAGGER, Pedestrian.State.GETUP]:
				continue
			var dist := p.global_position.distance_to(player.global_position)
			if dist <= GoreBalance.WALKER_RANGE:
				near.append([dist, p])
		near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		for k in mini(near.size(), GoreBalance.WALKERS_MAX - 1):
			list.append((near[k] as Array)[1])
	var keep := {}
	var placed := 0
	for n in list:
		var node: Node3D = n
		var id := node.get_instance_id()
		keep[id] = true
		var pos := node.global_position
		if not _walkers.has(id):
			_walkers[id] = {"last": pos, "blood": 0.0, "acc": 0.0, "side": 1.0, "heading": Vector3.ZERO}
		var w: Dictionary = _walkers[id]
		var last: Vector3 = w["last"]
		var moved := Vector2(pos.x - last.x, pos.z - last.z)
		w["last"] = pos
		var step := moved.length()
		if step > 1.2 or step < 0.001:
			continue                                  # Sprung (Teleport) oder Stillstand; im Auto läuft man nicht
		var heading := Vector3(moved.x, 0, moved.y) / step
		if float(w["blood"]) <= 0.0:
			for mk in fresh:
				var mark: Mark = mk
				var rr := mark.size_now * 0.5
				if Vector2(pos.x - mark.origin.x, pos.z - mark.origin.z).length() < rr and absf(pos.y - mark.origin.y) < 0.5:
					w["blood"] = GoreBalance.PRINT_BLOOD_START
					if node == player:
						Events.send("player_bloody", {"amount": GoreBalance.PLAYER_BLOODY_STEPS})
					break
		if float(w["blood"]) > 0.0 and placed < GoreBalance.PRINTS_PER_TICK:
			w["acc"] = float(w["acc"]) + step
			var run := step / maxf(dt, 0.001) > 3.0
			if float(w["acc"]) >= (GoreBalance.PRINT_STRIDE_RUN if run else GoreBalance.PRINT_STRIDE):
				w["acc"] = 0.0
				w["side"] = -float(w["side"])
				_print_at(pos, heading, float(w["side"]), float(w["blood"]))
				placed += 1
				w["blood"] = float(w["blood"]) - GoreBalance.PRINT_BLOOD_PER_STEP
	for id in _walkers.keys():
		if not keep.has(id) and float((_walkers[id] as Dictionary)["blood"]) <= 0.0:
			_walkers.erase(id)


func _print_at(pos: Vector3, heading: Vector3, side: float, blood: float) -> void:
	var side_v := Vector3(-heading.z, 0, heading.x)
	var p := pos + side_v * side * 0.1
	var hit := _ray_down(p + Vector3(0, 0.6, 0), 2.0)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var m := _acquire("print", "print")
	m.alpha = clampf(blood, 0.15, 1.0) * 0.8
	var size := GoreBalance.PRINT_SIZE
	# Der Abdruck ist länglich: Breite und Länge stecken in der Ausrichtung, der „Durchmesser“ bleibt 1
	_put(m, (hit["position"] as Vector3) + normal * 0.013, _heading_basis(normal, heading) * Basis.from_scale(Vector3(size.x, 1.0, size.y)), 1.0, 1.0, 0.01)
