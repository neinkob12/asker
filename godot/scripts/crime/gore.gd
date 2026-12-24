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

## Flüssigkeit mit Dicke (`tools/build_blood.py`: R, G Normale, B Dicke, A Deckung): dünn hellrot, dick fast schwarz, nass spiegelnd. Getrocknet wird vom
## Rand her, dort bleibt wie beim Kaffeefleck ein dunkler Saum.
const SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec4 tint : source_color = vec4(0.5, 0.02, 0.03, 1.0);
instance uniform float wet : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec4 t = texture(tex, UV);
	float thick = t.b;
	float here = smoothstep(0.0, 0.45, wet * 1.45 - (1.0 - thick) * 0.45);
	vec3 col = tint.rgb * mix(0.62, 0.22, smoothstep(0.1, 0.9, thick));
	float rim = smoothstep(0.02, 0.3, thick) * (1.0 - smoothstep(0.3, 0.75, thick));
	ALBEDO = col * mix(1.0 - 0.45 * rim, 1.0, here);
	ALPHA = t.a * tint.a * mix(0.86, 1.0, smoothstep(0.0, 0.5, thick));
	NORMAL_MAP = vec3(t.rg, 1.0);
	NORMAL_MAP_DEPTH = mix(0.35, 1.0, here);
	ROUGHNESS = mix(0.78, 0.17, here);
	SPECULAR = mix(0.2, 0.26, here);             // wenig, sonst wird die Lache unter blauem Himmel lila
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
var _textures := {}                             # Name -> Texture2D
var _mats := {}                                 # Name -> ShaderMaterial
var _shader: Shader
var _plane: PlaneMesh
var _hole_mesh: PlaneMesh
var _hole_mat: StandardMaterial3D
var _holes: Array[MeshInstance3D] = []
var _hole_next := 0
var _fx := {}                                   # Art -> Array[CPUParticles3D]
var _fx_next := {}
var body: BodyWounds                             # Stich- und Schusswunden (Auftrag 66)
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
	for id: String in GoreBalance.PICTURES:
		_add_texture(id, load("res://assets/blood/%s.webp" % GoreBalance.PICTURES[id]))
	body = BodyWounds.new(self)
	add_child(body)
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


# --- Bilder ---

func _add_texture(id: String, t: Texture2D) -> void:
	_textures[id] = t
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tex", t)
	_mats[id] = m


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
	if kind == "wound":
		return body.list.size() if body != null else 0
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
	var m := _acquire("stain", "stain%d" % (_rng.randi() % 4))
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
	if body != null:
		body.clear()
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
	if amount >= GoreBalance.MIST_FROM and _allowed("mist"):
		_burst("mist", pos, dir)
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
		_blood_on_vehicle(node, pos, normal, size * _size_scale(), "puddle%d" % (_rng.randi() % 3) if normal.y > 0.8 else "")


## Schrot aus der Nähe: Schwall hinter dem Getroffenen. `power` = Anteil der Kugeln, die getroffen haben (0 bis 1). Dichter Sprühstoß in der Luft,
## Fächer am Boden in Schussrichtung, viele Tropfen und ein großer Schwall mit Nebenspritzern an der Wand dahinter.
func blast(pos: Vector3, dir: Vector3, power: float) -> void:
	if not blood_on or not GoreBalance.ENABLED or not is_inside_tree() or power < GoreBalance.BLAST_MIN:
		return
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var flat := Vector3(d.x, 0, d.z)
	flat = flat.normalized() if flat.length() > 0.2 else Vector3.FORWARD
	_burst("blast", pos + d * 0.15, d + Vector3(0, 0.12, 0))
	if _allowed("mist"):
		_burst("cloud", pos + d * 0.2, d)
	if _allowed("drops"):
		_throw_drops(pos, d + Vector3(0, 0.1, 0), power, GoreBalance.BLAST_DROPS, GoreBalance.BLAST_SPEED, GoreBalance.BLAST_CONE)
	var space := get_world_3d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos, pos + d * GoreBalance.BLAST_WALL_RANGE, 1 | 4))
	var free: float = pos.distance_to(wall["position"]) if not wall.is_empty() else 99.0
	# Fächer am Boden: beginnt unter dem Getroffenen und endet vor der Wand
	var length := minf(GoreBalance.BLAST_FAN.y * lerpf(0.65, 1.0, power), free * 1.05)
	var hit := _ray_down(pos + flat * (0.25 + length * 0.45) + Vector3(0, 0.1, 0), 4.0)
	if not hit.is_empty() and length > 0.6:
		var normal: Vector3 = hit["normal"]
		var size := Vector3(GoreBalance.BLAST_FAN.x * lerpf(0.7, 1.0, power), 1.0, length) * _size_scale()
		_put(_acquire("stain", "fan%d" % (_rng.randi() % 2)), (hit["position"] as Vector3) + normal * 0.015, _heading_basis(normal, flat) * Basis.from_scale(Vector3(size.x, 1.0, size.z)), 0.55, 1.0, 0.18)
	if not _allowed("walls"):
		return
	if not wall.is_empty():
		_splash_on(wall, d, GoreBalance.BLAST_WALL * lerpf(0.6, 1.0, power) * lerpf(0.75, 1.0, clampf(free / 2.0, 0.0, 1.0)) * _size_scale(), "burst%d" % (_rng.randi() % 2))
	var right := d.cross(Vector3.UP).normalized()
	for i in 4:
		var way := (d + right * _rng.randf_range(-0.45, 0.45) + Vector3.UP * _rng.randf_range(-0.2, 0.4)).normalized()
		_splash_on(space.intersect_ray(PhysicsRayQueryParameters3D.create(pos, pos + way * GoreBalance.BLAST_WALL_RANGE, 1 | 4)), way, _rng.randf_range(0.35, 0.75) * _size_scale(), "")


func _throw_drops(pos: Vector3, dir: Vector3, amount: float, count := GoreBalance.DROPS_PER_SPURT, speed := Vector2(GoreBalance.DROP_SPEED_MIN, GoreBalance.DROP_SPEED_MAX), cone := GoreBalance.DROP_CONE) -> void:
	var n := int(round(float(count) * _scale() * clampf(amount, 0.3, 1.6)))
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
		var v := (base + Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.4, 0.8), _rng.randf_range(-1.0, 1.0)) * cone).normalized()
		v *= _rng.randf_range(speed.x, speed.y)
		var h := maxf(pos.y - gy, 0.0)
		var disc := v.y * v.y + 2.0 * 9.0 * h
		var t := (v.y + sqrt(disc)) / 9.0
		var land := Vector3(pos.x + v.x * t, gy, pos.z + v.z * t)
		if Vector2(land.x - pos.x, land.z - pos.z).length() > 6.0:
			continue
		_pending.append({"t": t, "pos": land, "size": lerpf(GoreBalance.DROP_SIZE_MIN, GoreBalance.DROP_SIZE_MAX, pow(_rng.randf(), 2.2)), "dir": Vector3(v.x, 0, v.z)})


func _land_drop(e: Dictionary) -> void:
	var p: Vector3 = e["pos"]
	var hit := _ray_down(p + Vector3(0, 0.8, 0), 2.2)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var d := float(e["size"]) * _size_scale()
	var at := (hit["position"] as Vector3) + normal * (0.011 + _rng.randf() * 0.004)
	var flight: Vector3 = e.get("dir", Vector3.ZERO)
	if flight.length() > GoreBalance.DASH_FROM:
		# schräg aufgetroffen: ein Strich, die Spitze zeigt in Flugrichtung, um so länger, je flacher er kam
		var stretch := clampf(flight.length() * 0.55, 0.9, 1.9)
		_put(_acquire("drop", "dash%d" % (_rng.randi() % 2)), at, _heading_basis(normal, flight.normalized()) * Basis.from_scale(Vector3(0.62, 1.0, 1.45 * stretch)), d * 0.6, d, 0.06)
	else:
		_put(_acquire("drop", "drop%d" % (_rng.randi() % 3)), at, surface_basis(normal, _rng.randf() * TAU), d * 0.5, d, 0.1)


## Spritzer an einer Fläche hinter dem Treffer. Fahrzeuge tragen den Fleck mit (Kind des Fahrzeugs).
func _wall_splash(pos: Vector3, dir: Vector3, amount: float) -> void:
	if _rng.randf() > GoreBalance.WALL_SPLASH_CHANCE:
		return
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var q := PhysicsRayQueryParameters3D.create(pos, pos + d * GoreBalance.WALL_SPLASH_RANGE, 1 | 4)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	_splash_on(hit, d, GoreBalance.WALL_SPLASH_SIZE * (0.6 + 0.4 * clampf(amount, 0.0, 1.5)) * _size_scale(), "")


## Spritzer an der getroffenen Fläche; `tex` leer = ein gewöhnlicher Wandspritzer
func _splash_on(hit: Dictionary, d: Vector3, size: float, tex: String) -> void:
	if hit.is_empty():
		return
	var n: Vector3 = hit["normal"]
	if n.dot(-d) < GoreBalance.WALL_MIN_FACING or n.y > 0.85 or n.y < -0.5:
		return
	var col := hit["collider"] as Node3D
	var on_vehicle: bool = col is CollisionObject3D and (((col as CollisionObject3D).collision_layer & 4) != 0)
	var p: Vector3 = (hit["position"] as Vector3) + n * 0.01
	if on_vehicle:
		_blood_on_vehicle(col, p, n, minf(size, 0.9))
		return
	var m := _acquire("wall", tex if tex != "" else "spray%d" % (_rng.randi() % 3))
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
	var use := tex if tex != "" else "spray%d" % (_rng.randi() % 3)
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
		"blood", "blast":
			# runde, im Flug gestreckte Tropfen, viele winzig, wenige groß
			p.amount = CrimeBalance.SPURT_PARTICLES
			p.lifetime = 0.6
			p.spread = 30.0
			p.initial_velocity_min = 1.0
			p.initial_velocity_max = 4.6
			p.gravity = Vector3(0, -9.8, 0)
			p.particle_flag_align_y = true
			p.scale_amount_min = 0.25
			p.scale_amount_max = 1.5
			var few := Curve.new()
			few.add_point(Vector2(0.0, 1.0))
			few.add_point(Vector2(1.0, 0.45))
			p.scale_amount_curve = few
			mesh.radial_segments = 8
			mesh.rings = 5
			mesh.radius = 0.0045
			mesh.height = 0.019
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mat.albedo_color = Color(0.42, 0.012, 0.016)
			mat.roughness = 0.25
			if kind == "blast":
				p.amount = 90
				p.lifetime = 0.8
				p.spread = 21.0
				p.initial_velocity_min = 1.2
				p.initial_velocity_max = 9.0
				p.scale_amount_max = 2.4
		"mist", "cloud":
			# feiner Nebel, nur einen Augenblick
			p.amount = 7
			p.lifetime = 0.2
			p.spread = 26.0
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 2.0
			p.damping_min = 4.0
			p.damping_max = 7.0
			p.gravity = Vector3(0, -1.5, 0)
			p.angle_min = -180.0
			p.angle_max = 180.0
			p.scale_amount_min = 0.4
			p.scale_amount_max = 1.2
			var open_up := Curve.new()
			open_up.add_point(Vector2(0.0, 0.35))
			open_up.add_point(Vector2(1.0, 1.0))
			p.scale_amount_curve = open_up
			var fade := Gradient.new()
			fade.set_color(0, Color(1, 1, 1, 0.42))
			fade.set_color(1, Color(1, 1, 1, 0.0))
			p.color_ramp = fade
			var quad := QuadMesh.new()
			quad.size = Vector2(0.17, 0.17)
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			mat.albedo_color = Color(0.36, 0.012, 0.016)
			mat.albedo_texture = load("res://assets/blood/nebel.webp")
			mat.vertex_color_use_as_albedo = true
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			if kind == "cloud":
				p.amount = 16
				p.lifetime = 0.34
				p.initial_velocity_max = 5.0
				p.scale_amount_max = 2.6
			quad.material = mat
			p.mesh = quad
			return p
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

## Wunde auf der Haut: `site` kommt von `WoundSite.find` (Teil, Knochen, Stelle und Normale im Knochenraum), `severity` 0 bis 1.
## Jede Figur trägt höchstens `WOUNDS_PER_PED` Wunden.
func add_wound(ped: Node3D, site: Dictionary, severity: float, blade := false) -> bool:
	return _allowed("wounds") and is_instance_valid(ped) and body.add(ped, site, blade, severity)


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
	return body.of(ped).size()


## Auftrag 56 (`home`): geduscht, der Spieler hinterlässt keine blutigen Spuren mehr.
func _on_player_washed(_d: Dictionary) -> void:
	var pl: Node = get_tree().get_first_node_in_group("player")
	if pl != null and _walkers.has(pl.get_instance_id()):
		(_walkers[pl.get_instance_id()] as Dictionary)["blood"] = 0.0


func _on_wounds_cleared(d: Dictionary) -> void:
	var ped := d.get("ped") as Node
	if ped == null or not is_instance_valid(ped):
		return
	body.remove(ped)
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
		add_wound(ped, site, sev, bool(d.get("blade", false)))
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
		_blood_on_vehicle(v, xf * hood, (xf.basis * Vector3.UP).normalized(), (0.4 + 0.25 * amount) * sc, "stain%d" % (_rng.randi() % 4))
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
	body.step(dt)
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
				if ped.crawling and v.get("from") != null:
					_smear(v["from"], pos)
				else:
					_trail_drop(pos + Vector3(_rng.randf_range(-0.12, 0.12), 0, _rng.randf_range(-0.12, 0.12)), GoreBalance.TRAIL_SIZE * _rng.randf_range(0.35, 1.25))
				v["from"] = pos
		if ped.state == Pedestrian.State.RAGDOLL and _allowed("trail"):
			_drag(v, pos)
		if bleeding and _allowed("puddle") and (float(v["still"]) >= GoreBalance.PUDDLE_STILL_TIME or (ped.crawling and ped.state == Pedestrian.State.KO and speed < 0.05)):
			_feed_puddle(v, ped)
		elif ped.dead and v["puddle"] != null:
			_feed_puddle(v, ped)


func _trail_drop(pos: Vector3, size: float) -> void:
	var hit := _ray_down(pos + Vector3(0, 0.5, 0), 2.0)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var m := _acquire("drop", "drop%d" % (_rng.randi() % 3))
	var d := size * _size_scale() * _rng.randf_range(0.8, 1.2)
	_put(m, (hit["position"] as Vector3) + normal * (0.011 + _rng.randf() * 0.004), surface_basis(normal, _rng.randf() * TAU), d * 0.5, d, 0.1)


## Ein blutender Körper rutscht über den Boden: breite Schleifspur, solange er aufliegt.
func _drag(v: Dictionary, pos: Vector3) -> void:
	if v.get("drag") == null:
		v["drag"] = pos
		return
	var from: Vector3 = v["drag"]
	if Vector2(pos.x - from.x, pos.z - from.z).length() < GoreBalance.DRAG_STEP:
		return
	v["drag"] = pos
	var hit := _ray_down(pos + Vector3(0, 0.2, 0), 3.0)
	if not hit.is_empty() and pos.y - (hit["position"] as Vector3).y < GoreBalance.DRAG_HIGH:
		_smear(from, pos, GoreBalance.DRAG_WIDTH)


## Schmierspur zwischen zwei Stellen (Kriechende, geschleifte Körper, Ausrutscher)
func _smear(from: Vector3, to: Vector3, wide := GoreBalance.SMEAR_WIDTH) -> void:
	var way := to - from
	way.y = 0.0
	if way.length() < 0.1 or way.length() > 1.0:
		return
	var hit := _ray_down((from + to) * 0.5 + Vector3(0, 0.5, 0), 2.0)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var m := _acquire("drop", "smear%d" % (_rng.randi() % 2))
	m.alpha = 0.85
	wide *= _size_scale() * _rng.randf_range(0.85, 1.15)
	_put(m, (hit["position"] as Vector3) + normal * (0.010 + _rng.randf() * 0.003), _heading_basis(normal, way.normalized()) * Basis.from_scale(Vector3(wide, 1.0, way.length() * 1.7)), 1.0, 1.0, 0.01)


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
		m = _acquire("puddle", "puddle%d" % (_rng.randi() % 3))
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
			var m := _acquire("print", "track")
			m.alpha = 0.7 * fade
			m.life *= 0.7
			var bas := _heading_basis(normal, dirv)
			_put(m, (hit["position"] as Vector3) + normal * 0.012, bas * Basis.from_scale(Vector3(0.19, 1.0, 1.0)), 1.0, 1.0, 0.01)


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
		var was_in: bool = w.get("in", false)
		var fast := step / maxf(dt, 0.001) > 3.0
		var pool: Mark = null
		for mk in fresh:
			var mark: Mark = mk
			var rr := mark.size_now * (0.2 if mark.tex.begins_with("smear") else 0.5)      # Schmierer sind schmal, ihr „Durchmesser“ ist immer 1
			if Vector2(pos.x - mark.origin.x, pos.z - mark.origin.z).length() < rr and absf(pos.y - mark.origin.y) < 0.5:
				pool = mark
				if mark.kind != "drop" and mark.size_now >= GoreBalance.STEP_MIN_SIZE:
					break                             # die große Lache zählt, ein Tropfen daneben nicht
		var deep := pool != null and pool.kind != "drop" and pool.size_now >= GoreBalance.STEP_MIN_SIZE and pool.age < pool.dry_time * GoreBalance.STEP_WET
		if pool != null:
			if float(w["blood"]) <= 0.0 and node == player:
				Events.send("player_bloody", {"amount": GoreBalance.PLAYER_BLOODY_STEPS})
			w["blood"] = GoreBalance.PRINT_BLOOD_START if deep or pool.kind == "stain" else maxf(float(w["blood"]), GoreBalance.PRINT_WEAR[1])
		if deep and not was_in:
			w["acc"] = 9.0                                # der erste Tritt spritzt sofort
		elif was_in and not deep:
			_slip(pos, heading, float(w["side"]), fast)
			w["acc"] = 0.0
		w["in"] = deep
		if float(w["blood"]) > 0.0 and placed < GoreBalance.PRINTS_PER_TICK:
			w["acc"] = float(w["acc"]) + step
			if float(w["acc"]) >= (GoreBalance.PRINT_STRIDE_RUN if fast else GoreBalance.PRINT_STRIDE):
				w["acc"] = 0.0
				w["side"] = -float(w["side"])
				if deep:
					_step_splash(pos, heading, float(w["side"]), fast)
				else:
					_print_at(pos, heading, float(w["side"]), float(w["blood"]))
					if float(w["blood"]) > float(GoreBalance.PRINT_WEAR[0]) and _rng.randf() < GoreBalance.SCUFF_CHANCE:
						var foot := pos + Vector3(-heading.z, 0, heading.x) * float(w["side"]) * 0.1
						_smear(foot + heading * 0.05, foot + heading * _rng.randf_range(0.2, 0.34), 0.1)
					if float(w["blood"]) > float(GoreBalance.PRINT_WEAR[0]) and _rng.randf() < 0.6:      # es tropft noch vom Schuh
						_trail_drop(pos + heading * _rng.randf_range(-0.3, 0.3) + Vector3(-heading.z, 0, heading.x) * float(w["side"]) * _rng.randf_range(0.12, 0.25), _rng.randf_range(0.025, 0.06))
				placed += 1
				w["blood"] = float(w["blood"]) - GoreBalance.PRINT_BLOOD_PER_STEP
	for id in _walkers.keys():
		if not keep.has(id) and float((_walkers[id] as Dictionary)["blood"]) <= 0.0:
			_walkers.erase(id)


## Tritt in eine nasse Lache: ein Kranz aus Spritzern um den Fuß, ein paar Tropfen fliegen nach vorn und zur Seite.
func _step_splash(pos: Vector3, heading: Vector3, side: float, fast: bool) -> void:
	var out := Vector3(-heading.z, 0, heading.x) * side
	var at := pos + out * 0.1
	var hit := _ray_down(at + Vector3(0, 0.6, 0), 2.0)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var ground: Vector3 = hit["position"]
	var d := _rng.randf_range(0.5, 0.62) * (1.45 if fast else 1.0)
	_put(_acquire("print", "step%d" % (_rng.randi() % 2)), ground + normal * 0.0135, _heading_basis(normal, heading), d * 0.7, d, 0.12)
	for i in GoreBalance.STEP_DROPS * (2 if fast else 1):
		if _pending.size() >= GoreBalance.PENDING_MAX:
			break
		var v := (heading * _rng.randf_range(-0.2, 1.0) + out * _rng.randf_range(-0.7, 1.0)) * (2.6 if fast else 1.5)
		var up := _rng.randf_range(0.6, 1.6)
		var t := up / 4.9
		_pending.append({"t": t, "pos": ground + Vector3(v.x * t, 0, v.z * t), "size": lerpf(0.02, 0.07, pow(_rng.randf(), 2.0)), "dir": Vector3(v.x, 0, v.z)})


## Der erste Schritt aus der Lache rutscht ein Stück: ein Schmierer in Laufrichtung.
func _slip(pos: Vector3, heading: Vector3, side: float, fast: bool) -> void:
	var at := pos + Vector3(-heading.z, 0, heading.x) * side * -0.1
	var length := GoreBalance.SLIP_LENGTH * (2.0 if fast else 1.0) * _rng.randf_range(0.8, 1.2)
	_smear(at - heading * length * 0.5, at + heading * length * 0.5, GoreBalance.SLIP_WIDTH)


func _print_at(pos: Vector3, heading: Vector3, side: float, blood: float) -> void:
	var side_v := Vector3(-heading.z, 0, heading.x)
	var p := pos + side_v * side * 0.1
	var hit := _ray_down(p + Vector3(0, 0.6, 0), 2.0)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var wear := 0 if blood > float(GoreBalance.PRINT_WEAR[0]) else (1 if blood > float(GoreBalance.PRINT_WEAR[1]) else 2)
	var m := _acquire("print", "sole_%s%d" % ["r" if side > 0.0 else "l", wear])
	m.alpha = lerpf(0.5, 0.94, clampf(blood, 0.0, 1.0))
	var size := GoreBalance.PRINT_SIZE * _rng.randf_range(0.97, 1.05)
	heading = heading.rotated(Vector3.UP, -side * _rng.randf_range(0.04, 0.2))      # Füße zeigen leicht nach außen
	# Der Abdruck ist länglich: Breite und Länge stecken in der Ausrichtung, der „Durchmesser“ bleibt 1
	_put(m, (hit["position"] as Vector3) + normal * 0.013, _heading_basis(normal, heading) * Basis.from_scale(Vector3(size.x, 1.0, size.y)), 1.0, 1.0, 0.01)
