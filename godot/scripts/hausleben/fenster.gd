extends Node3D
## Teil `fenster` von `hausleben` (Auftrag 69): Fenster der Wohnungen gehen auf und zu, Rollläden kommen abends herunter, Vorhänge werden zugezogen, Licht geht an und aus.
## Was ein Fenster tut, folgt aus Uhr, Wetter und einem festen Wurf je Fenster (`plan`): Es muss also nichts gemerkt werden, und in der Ferne kostet es nichts.
## Gezeichnet werden alle zusammen (ein MultiMesh, shaders/hausleben_fenster.gdshader) über den gemalten Fenstern der Wand.
## Andere Teile greifen mit `hold(o, was, Wert, Sekunden)` ein: Dann gilt das statt des Plans.

const B := preload("res://scripts/hausleben/hausleben_balance.gd")
const KEYS := ["open", "shut", "curt", "light"]


class Slot extends RefCounted:
	var o := 0
	var at := Vector3.ZERO
	var out := Vector3.ZERO
	var cur := [0.0, 0.0, 0.0, 0.0]
	var want := [0.0, 0.0, 0.0, 0.0]
	var force := {}                      # Nummer des Werts -> [Wert, bis (s)]
	var dirty := true
	var loud: AudioStreamPlayer3D


var slots := {}                          # Nummer des Fensters -> Slot
var mm: MultiMesh
var stats := {"moved": 0, "seen": 0}
var _sys: HauslebenSystem
var _teile: Node
var _mat: ShaderMaterial
var _at := Vector3(1e9, 0, 0)
var _now := 0.0
var _scan: Array[Vector2i] = []
var _fresh := true
var _turn := 0
var _ring: Array = []                    # alle Fenster, reihum gefragt
var _busy: Array[Slot] = []              # hier bewegt sich gerade etwas
var _night := -1.0
var _again := 0.0


func setup(sys: HauslebenSystem) -> void:
	_sys = sys
	_teile = sys.part("teile")
	Events.on("stromausfall", _on_blackout)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/hausleben_fenster.gdshader")
	var quad := ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = int(B.WIN_MAX[1])
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-3000, -50, -3000), Vector3(6000, 200, 6000))
	var inst := MultiMeshInstance3D.new()
	inst.name = "Fenster"
	inst.multimesh = mm
	inst.material_override = _mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _exit_tree() -> void:
	Events.off("stromausfall", _on_blackout)


func clear() -> void:
	for s: Slot in slots.values():
		_hush(s)
	slots.clear()
	_busy.clear()
	_ring.clear()
	_at = Vector3(1e9, 0, 0)
	_fresh = true
	mm.visible_instance_count = 0


## Von außen: Dieser Wert gilt für `sec` Sekunden. Rückgabe: ob das Fenster nah genug ist.
func hold(o: int, key: String, to: float, sec: float) -> bool:
	var s: Slot = slots.get(o)
	if s == null:
		if _teile == null or not _teile.ready_:
			return false
		s = _make(o)
		slots[o] = s
	s.force[KEYS.find(key)] = [to, _now + sec]
	_aim(s)
	return true


func let_go(o: int, key: String) -> void:
	var s: Slot = slots.get(o)
	if s != null:
		s.force.erase(KEYS.find(key))
		_aim(s)


func value(o: int, key: String) -> float:
	var s: Slot = slots.get(o)
	return float(s.cur[KEYS.find(key)]) if s != null else 0.0


static func luck(o: int, salt: int) -> float:
	return float(absi(hash(o * 8191 + salt)) % 10007) / 10007.0


static func by_hour(table: Array, h: float) -> float:
	for i in table.size() - 1:
		if h <= float(table[i + 1][0]):
			return lerpf(table[i][1], table[i + 1][1], inverse_lerp(table[i][0], table[i + 1][0], h))
	return table[-1][1]


## Was dieses Fenster nach Uhr und Wetter tut: [Flügel, Rollladen, Vorhang, Licht].
func plan(o: int) -> Array:
	var h := _sys.hour()
	var a := luck(o, 1)
	var b := luck(o, 2)
	var c := luck(o, 3)
	var out := [0.0, 0.0, 0.0, 0.0]
	if a < B.WIN_SHUTTER and _is_simple(o):
		if h > 20.0 + 2.8 * b or h < 6.0 + 2.6 * c:
			out[1] = 1.0 if c < 0.6 else 0.72 + 0.2 * b
	elif a > 1.0 - B.WIN_CURTAIN:
		if h > 18.6 + 3.4 * b or h < 6.6 + 2.4 * c:
			out[2] = 1.0 if c < 0.7 else 0.7
	if out[1] < 0.5 and _sys.rain < 0.08 and not _sys.storm:
		var block := floori(_sys.clock() * 1.25 + b)
		if luck(o, 100 + block) < by_hour(B.WIN_AIR, h):
			out[0] = 0.22 if c < 0.4 else 1.0
	return out


func _is_simple(o: int) -> bool:
	return _teile.name_of(o) == "f_einfach" and _teile.arch(o) == 0


func _make(o: int) -> Slot:
	var s := Slot.new()
	s.o = o
	s.at = _teile.pos(o)
	s.out = _teile.outward(o)
	return s


func _aim(s: Slot) -> void:
	s.want = plan(s.o)
	for k: int in s.force.keys():
		if float(s.force[k][1]) < _now:
			s.force.erase(k)
		else:
			s.want[k] = s.force[k][0]
	if s.cur != s.want and not _busy.has(s):
		_busy.append(s)


func pace() -> int:
	return 1 if not _busy.is_empty() or not _scan.is_empty() else 7


func tick(delta: float) -> void:
	if _teile == null or not _teile.ready_:
		return
	_now += delta
	if absf(_sys.night - _night) > 0.004:
		_night = _sys.night
		_mat.set_shader_parameter("night", _night)
	if _sys.jumped:
		_fresh = true
		_at = Vector3(1e9, 0, 0)
	var eye := _sys.eye()
	_again -= delta
	if _scan.is_empty() and (eye.distance_to(_at) > B.WIN_STEP or _again <= 0.0):
		_again = 12.0                      # Spielzeit läuft: nach neun Spielminuten will vielleicht ein anderes Fenster etwas
		_begin_scan(eye)
	_look(eye)
	# reihum: Wer will jetzt etwas anderes?
	for i in 2:
		_turn += 1
		if _turn >= _ring.size():
			_turn = 0
			_ring = slots.values()
		if not _ring.is_empty() and slots.get((_ring[_turn] as Slot).o) == _ring[_turn]:
			_aim(_ring[_turn])
	var changed := false
	for i in range(_busy.size() - 1, -1, -1):
		var s := _busy[i]
		if s.cur != s.want:
			changed = _move(s, delta, eye) or changed
		else:
			_hush(s)
			_busy.remove_at(i)
			changed = true
	if changed or slots.size() != int(stats["seen"]):
		_write(eye)


func _begin_scan(eye: Vector3) -> void:
	_fresh = _fresh or eye.distance_to(_at) > B.WIN_RANGE
	_at = eye
	_scan.clear()
	var c: float = _teile.CELL
	for x in range(floori((eye.x - B.WIN_RANGE) / c), floori((eye.x + B.WIN_RANGE) / c) + 1):
		for z in range(floori((eye.z - B.WIN_RANGE) / c), floori((eye.z + B.WIN_RANGE) / c) + 1):
			_scan.append(Vector2i(x, z))
	_scan.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2((a.x + 0.5) * c - eye.x, (a.y + 0.5) * c - eye.z).length_squared() > Vector2((b.x + 0.5) * c - eye.x, (b.y + 0.5) * c - eye.z).length_squared())
	for s: Slot in slots.values():
		if s.at.distance_to(eye) > B.WIN_RANGE + 8.0 and s.force.is_empty():
			_hush(s)
			slots.erase(s.o)


## Ein paar Zellen je Bild, die nächsten zuerst; beim Laden und Zeitsprung alle auf einmal, dann steht auch alles schon.
func _look(eye: Vector3) -> void:
	var most := int(B.WIN_MAX[clampi(DetailsSystem.level(), 1, 3)])
	var budget := 500 if _fresh else 3
	if _fresh:
		for s: Slot in slots.values():
			_aim(s)
			s.cur = s.want.duplicate()
	while budget > 0 and not _scan.is_empty():
		budget -= 1
		for o: int in _teile.cell_list("win", _scan.pop_back()):
			if slots.has(o) or slots.size() >= most:
				continue
			var at: Vector3 = _teile.pos(o)
			if at.y < B.WIN_FROM or at.distance_to(eye) > B.WIN_RANGE:
				continue
			var p := plan(o)
			if p[0] + p[1] + p[2] <= 0.0:
				continue
			var s := _make(o)
			s.want = p
			if _fresh or at.distance_to(eye) > B.WIN_RANGE * 0.8 or not _seen(at):
				s.cur = p.duplicate()              # war schon so, ehe man um die Ecke kam
			slots[o] = s
			if s.cur != s.want:
				_busy.append(s)
	if _scan.is_empty():
		_fresh = false


func _seen(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(at)


func _move(s: Slot, delta: float, eye: Vector3) -> bool:
	var before: Array = s.cur.duplicate()
	for k in 4:
		if k == 3 and s.want[3] == 0.0 and s.cur[0] > 0.0:
			continue                               # solange das Fenster offen steht, sieht man in dasselbe Zimmer
		s.cur[k] = move_toward(s.cur[k], s.want[k], delta * float(B.WIN_SPEED[KEYS[k]]) * (2.2 if s.force.has(k) else 1.0))
	if s.at.distance_to(eye) < B.WIN_HEAR:
		if before[0] <= 0.0 and s.cur[0] > 0.0:
			HausTon.at(self, "fenster_auf", s.at, -6.0, 24.0)
		elif before[0] > 0.0 and s.cur[0] <= 0.0:
			HausTon.at(self, "fenster_zu", s.at, -5.0, 26.0)
		if before[2] == 0.0 and s.cur[2] > 0.0 or before[2] == 1.0 and s.cur[2] < 1.0:
			HausTon.at(self, "vorhang", s.at, -12.0, 14.0)
		if s.cur[1] != s.want[1]:
			if s.loud == null:
				s.loud = HausTon.loop(self, "rollladen", s.at, -7.0, 28.0)
		elif s.loud != null:
			_hush(s)
			HausTon.at(self, "fenster_zu", s.at, -9.0, 22.0)
	stats["moved"] += 1
	return true


func _hush(s: Slot) -> void:
	if is_instance_valid(s.loud):
		s.loud.queue_free()
	s.loud = null


func _write(_eye: Vector3) -> void:
	var n := 0
	for s: Slot in slots.values():
		if n >= mm.instance_count:
			break
		if s.cur[0] + s.cur[1] + s.cur[2] + s.cur[3] <= 0.0:
			if s.want == s.cur and s.force.is_empty():
				slots.erase(s.o)
			continue
		var x: Transform3D = _teile.opening(s.o)
		var size: Vector2 = _teile.size(s.o)
		x.origin += s.out * 0.014
		x.basis = x.basis.scaled_local(Vector3(size.x, size.y, 1.0))
		mm.set_instance_transform(n, x)
		var c: Color = _teile.tint(s.o)
		c.a = _teile.arch(s.o) * 0.5
		mm.set_instance_color(n, c)
		mm.set_instance_custom_data(n, Color(s.cur[0], s.cur[1], s.cur[2], s.cur[3]))
		n += 1
	mm.visible_instance_count = n
	stats["seen"] = slots.size()


## Nach einem Knall in der Nacht: Viele machen sofort das Licht aus, ein paar andere erst an.
func startle(at: Vector3, r: float) -> int:
	if _sys.night < 0.4 or _teile == null or not _teile.ready_:
		return 0
	var n := 0
	for o: int in _teile.near("win", at, r):
		if n >= 40 or slots.size() >= mm.instance_count:
			break
		var w := randf()
		if (_teile.pos(o) as Vector3).y < B.WIN_FROM or w > 0.55:
			continue
		hold(o, "light", 1.0 if w < 0.09 else 0.5, randf_range(9.0, 30.0))
		n += 1
	return n


## Ein Schaltkasten ist weg (System `anprall`): Im Umkreis wird es in den Fenstern dunkel, die nächsten zuerst.
func _on_blackout(d: Dictionary) -> void:
	if _sys.night < 0.4 or _teile == null or not _teile.ready_:
		return
	var at: Vector3 = d["pos"]
	var list := Array(_teile.near("win", at, float(d.get("radius", 60.0)))).filter(func(o: int) -> bool: return (_teile.pos(o) as Vector3).y > B.WIN_FROM)
	list.sort_custom(func(a: int, b: int) -> bool: return (_teile.pos(a) as Vector3).distance_squared_to(at) < (_teile.pos(b) as Vector3).distance_squared_to(at))
	for o: int in list:
		if not slots.has(o) and slots.size() >= mm.instance_count:
			continue
		hold(o, "light", 0.5, B.BLACKOUT + randf() * 6.0)


func cheats(add: Callable, _place: Callable) -> void:
	for e: Array in [["Fenster ringsum öffnen", "open", 1.0], ["Rollläden ringsum herunter", "shut", 1.0], ["Vorhänge ringsum zu", "curt", 1.0]]:
		add.call("Hausleben", e[0], func() -> String:
			var n := 0
			for o: int in _teile.near("win", _sys.player_pos(), 30.0):
				if (_teile.pos(o) as Vector3).y > B.WIN_FROM and n < 40 and (e[1] != "shut" or _is_simple(o)):
					hold(o, e[1], e[2], 30.0 + n * 0.3)
					n += 1
			return "%d Fenster, eine halbe Minute lang" % n)
