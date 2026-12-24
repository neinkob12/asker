class_name BodyWounds
extends Node3D
## Wunden am Körper (Auftrag 66, Wünsche des Spielers: „Stichwunden, und die bluten dann die ganze Zeit“, „auch Schusswunden“): Schnitt oder
## Einschussloch genau an der Trefferstelle, darum Stoff, der sich vollsaugt und nach unten läuft, und Tropfen, die nicht aufhören, bis jemand hilft.
## Alles sind Decals am Knochen, sie legen sich um den Körper. Gehört `Gore` und richtet sich nach dessen Stufe („aus“ zeigt nichts, „wenig“ nur
## die Wunde und einen kleinen Fleck). Beschreibung: docs/blut.md, „Stich- und Schusswunden“.

const MAX := 36                          # so viele Wunden gibt es zugleich (die älteste weicht)
const PER_PED := GoreBalance.WOUNDS_PER_PED
const DRIPPING := 6                      # so viele davon tropfen sichtbar (die nächsten am Spieler)
const RANGE := 30.0                      # m: weiter weg tropft nichts
const CUT := Vector2(0.030, 0.062)       # m: Breite und Länge des Bilds mit dem Schnitt (der Schnitt selbst ist gut 4 cm lang)
const HOLE := Vector2(0.034, 0.056)      # m: Bild mit dem Einschuss, leicht bis schwer (das Loch selbst ist ein Drittel davon)
const CLUSTER := 0.11                    # m: Löcher so nah beieinander (Schrot, Dauerfeuer) bluten in einen gemeinsamen Fleck
const SOAK := Vector2(0.20, 0.355)       # m: Bild mit dem Fleck in der Kleidung; es bleibt gleich groß, das Blut darin breitet sich aus
const SOAK_AT := 0.26                    # die Wunde liegt um diesen Anteil der Höhe über der Bildmitte (`build_blood.py`)
const STAGES := 12                       # Stufen je Fleck
const STAGES_FEW := 4                    # „wenig“: weiter läuft es nicht
const ON_LIMB := {"arm": 0.55, "leg": 0.8, "head": 0.5}      # auf schmalen Teilen bleibt der Fleck kleiner
const SOAK_TIME := 45.0                  # s: so lange wächst er
const DEEP := 0.16                       # m: so tief greift das Bild (die Trefferhülle liegt unter weiter Kleidung einige cm unter dem Stoff)
const DROP_EVERY := Vector2(0.6, 1.5)   # s zwischen zwei Tropfen auf dem Boden
const DEAD_FLOW := 0.3                   # ein Toter blutet langsam weiter, das Herz drückt nicht mehr

class Wound:
	var ped := 0                         # Instanz-ID
	var hook: Node3D                     # hängt am Knochen, −Y zeigt in den Körper
	var blade := false                   # Schnitt oder Einschuss
	var mark: Decal
	var soak: Decal                      # fehlt, wenn die Wunde im Fleck einer anderen liegt
	var part := ""
	var look := 0                        # welcher Fleck
	var stage := -1
	var normal := Vector3.UP             # im Knochenraum
	var seen := 0                        # Takte am Knochen
	var age := 0.0
	var next := 0.0

var gore: Gore
var list: Array[Wound] = []
var drops := 0                           # Zähler für die Prüfung
var _cut_tex: ImageTexture
var _hole_tex: Array[ImageTexture] = []
var _soak_tex: Array = []                # je Variante die Stufen
var _wet: ImageTexture
var _drip: Array[CPUParticles3D] = []
var _rng := RandomNumberGenerator.new()


func _init(g: Gore) -> void:
	gore = g
	name = "Koerperwunden"
	_rng.seed = GoreBalance.SEED + 66


func _ready() -> void:
	_cut_tex = _cut_image()
	for i in 3:
		var row: Array[Texture2D] = []
		for k in STAGES:
			row.append(load("res://assets/blood/lauf_%d_%02d.webp" % [i, k]))
		_soak_tex.append(row)
		_hole_tex.append(_hole_image(i))
	var o := Image.create(4, 4, false, Image.FORMAT_RGB8)
	o.fill(Color(1.0, 0.22, 0.0))        # nass: glatt, kein Metall
	_wet = ImageTexture.create_from_image(o)
	var mesh := SphereMesh.new()
	mesh.radius = 0.0026
	mesh.height = 0.011
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GoreBalance.COLOR_WET * 0.75
	mat.roughness = 0.5
	mesh.material = mat
	for i in DRIPPING:
		var p := CPUParticles3D.new()
		p.mesh = mesh
		p.amount = 5
		p.lifetime = 0.5
		p.randomness = 0.7
		p.lifetime_randomness = 0.3
		p.local_coords = false
		p.direction = Vector3.DOWN
		p.spread = 12.0
		p.initial_velocity_min = 0.05
		p.initial_velocity_max = 0.25
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.2
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.emitting = false
		add_child(p)
		_drip.append(p)


## Neue Wunde. `site`: Knochen, Stelle und Normale im Knochenraum (`Pedestrian.part_at`), `blade` Schnitt statt Loch, `severity` 0 bis 1.
func add(ped: Node3D, site: Dictionary, blade: bool, severity := 0.5) -> bool:
	var sk := ped.get("skeleton") as Skeleton3D
	if sk == null or site.is_empty():
		return false
	var mine := of(ped)
	if mine.size() >= PER_PED:
		_drop(mine[0])
	if list.size() >= MAX:
		_drop(list[0])
	var att := gore._attachment(ped, sk, String(site["bone"]))
	var s := Wound.new()
	s.ped = ped.get_instance_id()
	s.part = String(site.get("part", ""))
	s.hook = Node3D.new()
	s.blade = blade
	s.hook.name = "Schnitt" if blade else "Einschuss"
	att.add_child(s.hook)
	s.normal = site["lnormal"]
	if s.part in ["arm", "leg"]:
		s.normal.y *= 0.15                            # quer zum Knochen (Y): schräg zöge das Bild Streifen bis auf die Hand
	s.normal = s.normal.normalized()
	s.hook.position = site["lpos"]
	_aim(s, (sk.global_basis * sk.get_bone_global_pose(sk.find_bone(String(site["bone"]))).basis).orthonormalized())
	if blade:
		s.mark = _decal(_cut_tex, 0.2)
		s.mark.rotation.y = deg_to_rad(_rng.randf_range(-28.0, 28.0))
		s.mark.size = Vector3(CUT.x * 1.25, DEEP, CUT.y * 1.25)
	else:
		var d := lerpf(HOLE.x, HOLE.y, clampf(severity * 1.6, 0.0, 1.0))
		s.mark = _decal(_hole_tex[_rng.randi() % _hole_tex.size()], 0.2)
		s.mark.rotation.y = _rng.randf() * TAU
		s.mark.size = Vector3(d, DEEP, d)
	s.hook.add_child(s.mark)
	if not _in_stain(s):
		s.look = _rng.randi() % _soak_tex.size()
		s.soak = _decal(_soak_tex[s.look][0], 0.05)
		s.hook.add_child(s.soak)
	s.next = 0.2
	list.append(s)
	_grow(s)
	return true


## Lage am Knochen (`bone` in der Welt): Y aus dem Körper heraus, Z des Bilds am Körper hinunter, dorthin läuft das Blut
func _aim(s: Wound, bone: Basis) -> void:
	var n := s.normal
	var down := bone.inverse() * Vector3.DOWN
	down = down - n * down.dot(n)
	if down.length() < 0.45:                              # liegt fast oben auf: Es läuft seitlich hinunter, quer über Arm oder Bein
		down = n.cross(Vector3.UP if absf(n.y) < 0.8 else Vector3.RIGHT)
	down = down.normalized()
	s.hook.basis = Basis(n.cross(down), n, down)


## Liegt an diesem Knochen schon ein Fleck, in den die Wunde hineinblutet?
func _in_stain(s: Wound) -> bool:
	for o in list:
		if o.ped == s.ped and o.soak != null and is_instance_valid(o.hook) and o.hook.get_parent() == s.hook.get_parent() \
				and o.normal.dot(s.normal) > 0.3 and o.hook.position.distance_to(s.hook.position) < CLUSTER:
			return true
	return false


func of(ped: Node) -> Array[Wound]:
	var id := ped.get_instance_id()
	return list.filter(func(s: Wound) -> bool: return s.ped == id)


func _stains(ped: Node) -> int:
	return of(ped).filter(func(s: Wound) -> bool: return s.soak != null).size()


func remove(ped: Node) -> void:
	for s in of(ped):
		_drop(s)


func clear() -> void:
	for s in list.duplicate():
		_drop(s)


func _drop(s: Wound) -> void:
	list.erase(s)
	if is_instance_valid(s.hook):
		s.hook.free()


func _decal(tex: Texture2D, sort: float) -> Decal:
	var d := Decal.new()
	d.texture_albedo = tex
	d.texture_orm = _wet
	d.normal_fade = 0.55             # nur, was wirklich zur Wunde zeigt, sonst zieht das Bild Streifen
	d.upper_fade = 0.06
	d.lower_fade = 0.06
	d.sorting_offset = sort
	d.distance_fade_enabled = true
	d.distance_fade_begin = float(GoreBalance.VIS_RANGE["wound"])
	d.distance_fade_length = 6.0
	return d


func _grow(s: Wound) -> void:
	if s.soak == null:
		return
	var u := 1.0 - pow(1.0 - clampf(s.age / SOAK_TIME, 0.0, 1.0), 2.2)
	var k := mini(int(u * STAGES), (STAGES if gore._allowed("soak") else STAGES_FEW) - 1)
	if k == s.stage:
		return
	s.stage = k
	s.soak.texture_albedo = _soak_tex[s.look][k]
	var h: float = SOAK.y * float(ON_LIMB.get(s.part, 1.0))
	s.soak.size = Vector3(h * SOAK.x / SOAK.y, DEEP, h)
	s.soak.position = Vector3(0, 0, h * SOAK_AT)


## Takt von `Gore` (0,1 s)
func step(dt: float) -> void:
	var near: Array = []
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for s: Wound in list.duplicate():
		var ped := instance_from_id(s.ped) as Pedestrian
		if ped == null or not is_instance_valid(s.hook) or not ped.is_inside_tree():
			_drop(s)
			continue
		if s.seen < 3:
			s.seen += 1                               # die Haltung gilt erst, wenn alle Schichten gerechnet haben: noch einmal ausrichten
			if s.seen > 1:
				_aim(s, (s.hook.get_parent() as Node3D).global_basis.orthonormalized())
		if not (ped.bleeds_on or ped.dead):
			continue                                  # verbunden: Der Fleck bleibt, es kommt nichts nach
		var flow := DEAD_FLOW if ped.dead else 1.0
		s.age += dt * flow
		if s.age < SOAK_TIME + dt:
			_grow(s)
		var far := cam.global_position.distance_to(s.hook.global_position) if cam != null else 0.0
		if far > RANGE or s.soak == null:                # ohne eigenen Fleck: der gemeinsame tropft schon
			continue
		near.append([far, s, flow])
		s.next -= dt * flow
		if s.next <= 0.0:
			s.next = _rng.randf_range(DROP_EVERY.x, DROP_EVERY.y) * (1.0 + 0.5 * float(_stains(ped) - 1))      # viele Wunden füllen nicht den Ring der Tropfen
			if gore._allowed("drops") and not _lies(ped):
				drops += 1
				gore._trail_drop(s.hook.global_position + Vector3(_rng.randf_range(-0.05, 0.05), 0, _rng.randf_range(-0.05, 0.05)), GoreBalance.DROP_SIZE_MIN * _rng.randf_range(0.6, 1.3))
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in DRIPPING:
		var on := i < near.size() and gore._allowed("drops")
		if on:
			var s: Wound = near[i][1]
			var ped := instance_from_id(s.ped) as Pedestrian
			on = not _lies(ped)                       # im Liegen läuft es in die Lache
			_drip[i].global_position = s.hook.global_transform * Vector3(0, 0.012, 0.01)
		_drip[i].emitting = on


static func _lies(ped: Pedestrian) -> bool:
	return ped.state in [Pedestrian.State.KO, Pedestrian.State.DEAD, Pedestrian.State.RAGDOLL]


# --- Bilder aus Zahlen ---

## Ein Schnitt: dunkler Spalt, innen feuchtes Rot, ausgefranster Rand aus Blut
func _cut_image() -> ImageTexture:
	var w := 64
	var h := 128
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.09
	for y in h:
		for x in w:
			var u := (x + 0.5) / w * 2.0 - 1.0
			var v := (y + 0.5) / h * 2.0 - 1.0
			var e := noise.get_noise_2d(x, y)
			var body := maxf(1.0 - pow(absf(v) / 0.72, 2.0), 0.0)
			var gap := 0.17 * body                                 # halbe Breite des Spalts, spitz an beiden Enden
			var lip := gap + 0.13 * sqrt(body) + 0.04 * e
			var a := absf(u + 0.05 * sin(v * 3.0))
			var c := Color(0.14, 0.005, 0.007, 0.0)
			if body > 0.0 and a < gap:
				c = Color(0.035, 0.0, 0.003).lerp(Color(0.16, 0.004, 0.008), smoothstep(gap * 0.5, gap, a))
				c.a = 1.0
			elif body > 0.0 and a < lip:
				c = Color(0.28, 0.018, 0.018).lerp(Color(0.16, 0.006, 0.009), smoothstep(gap, lip, a))
				c.a = 1.0
			else:
				c.a = clampf(1.0 - (sqrt(u * u * 0.9 + v * v) - 0.45 - 0.3 * e) / 0.4, 0.0, 1.0) * 0.85
				c.a *= smoothstep(1.0, 0.8, absf(u)) * smoothstep(1.0, 0.85, absf(v))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Ein Einschuss: rundes dunkles Loch, ausgefranster Stoff, nasser Rand
func _hole_image(variant: int) -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 70 + variant
	noise.frequency = 0.11
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var e := noise.get_noise_2d(x, y)
			var ang := atan2(v, u)
			var d := sqrt(u * u + v * v)
			var hole := 0.27 + 0.05 * e + 0.018 * sin(5.0 * ang + variant)
			var lip := hole + 0.13 + 0.06 * sin(9.0 * ang + 2.0 * variant) * (0.6 + e)
			var c: Color
			if d < hole:
				c = Color(0.02, 0.0, 0.002).lerp(Color(0.11, 0.003, 0.006), smoothstep(hole * 0.55, hole, d))
				c.a = 1.0
			elif d < lip:
				c = Color(0.25, 0.015, 0.016).lerp(Color(0.15, 0.006, 0.008), smoothstep(hole, lip, d))
				c.a = 1.0
			else:
				c = Color(0.14, 0.005, 0.007)
				c.a = clampf(1.0 - (d - 0.5 - 0.35 * e) / 0.4, 0.0, 1.0) * 0.85 * smoothstep(1.0, 0.85, d)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
