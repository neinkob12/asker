extends Node
## Teil `teile` von `hausleben` (Auftrag 69): Lage aller Fenster, Balkone, Haustüren, Klimageräte und Blumenkästen aus `data/fassaden.bin`, im Hintergrund gelesen
## und nach Zellen sortiert. Die anderen Teile fragen `near(...)` und bekommen Nummern, mit `xf`, `size`, `tint` lesen sie dazu, was sie brauchen.

const CELL := 16.0
const PART := 11
const WINDOW := Vector2(0.58, 1.88)      # halbe Breite und Höhe eines Fensters in Größe 1 (`tools/facade_kit.py`)
const KINDS := {"win": ["f_"], "balkon": ["b_eisen", "b_stein", "b_beton"], "tuer": ["t_"], "klima": ["klima"], "kasten": ["blumen"]}

var ready_ := false
var count: int:
	get:
		@warning_ignore("integer_division")
		return _d.size() / PART
var _d := PackedFloat32Array()
var _names := PackedStringArray()
var _cells := {}                         # Art -> {Vector2i: PackedInt32Array}
var _leaf := {}                          # Haustür -> [Farbe, Höhe der Öffnung (m)] (tools/build_haustueren.py)
var _doors := {}                         # Balkon -> Größe seiner Tür
var _task := -1


func setup(_sys: HauslebenSystem) -> void:
	if not Fassaden.wanted():
		return                           # die alten Häuser haben andere Fenster
	_task = PoolWait.add(_read, "Hausleben: Fenster")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		PoolWait.on_delete(_task)


func tick(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		PoolWait.done(_task)
		_task = -1
		ready_ = not _cells.is_empty()


## Sofort fertig (Prüfung, Film).
func finish() -> void:
	if _task >= 0:
		PoolWait.done(_task)
		_task = -1
		ready_ = not _cells.is_empty()


func _read() -> void:
	var raw := FileAccess.get_file_as_bytes("res://data/fassaden.bin")
	var head: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/fassaden.json"))
	if raw.size() < 8 or not head is Dictionary:
		return
	var names := PackedStringArray((head as Dictionary).get("teile", []))
	var kind_of := []
	for n in names:
		var k := ""
		for key: String in KINDS:
			for word: String in KINDS[key]:
				if n.begins_with(word) and not n.begins_with("f_bank"):
					k = key
		kind_of.append(k)
	var d := raw.slice(8 + raw.decode_u32(0) * 128).to_float32_array()
	var cells := {}
	for key: String in KINDS:
		cells[key] = {}
	for i in raw.decode_u32(4):
		var o := i * PART
		var k: String = kind_of[int(d[o])]
		if k == "":
			continue
		var c := Vector2i(floori(d[o + 1] / CELL), floori(d[o + 3] / CELL))
		var by: Dictionary = cells[k]
		var list: PackedInt32Array = by.get(c, PackedInt32Array())
		list.append(o)
		by[c] = list
	var doors := FileAccess.get_file_as_bytes("res://data/hausleben_tueren.bin").to_int32_array()
	for i in range(0, doors.size() - 2, 3):
		var c := doors[i + 1]
		_leaf[doors[i] * PART] = [Color8(c >> 16 & 255, c >> 8 & 255, c & 255), doors[i + 2] / 100.0]
	_d = d
	_names = names
	_cells = cells


func cell_list(kind: String, c: Vector2i) -> PackedInt32Array:
	return (_cells.get(kind, {}) as Dictionary).get(c, PackedInt32Array())


## Nummern aller Teile dieser Art, höchstens `r` m entfernt (waagerecht).
func near(kind: String, at: Vector3, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var by: Dictionary = _cells.get(kind, {})
	for x in range(floori((at.x - r) / CELL), floori((at.x + r) / CELL) + 1):
		for z in range(floori((at.z - r) / CELL), floori((at.z + r) / CELL) + 1):
			for o: int in by.get(Vector2i(x, z), PackedInt32Array()):
				if Vector2(_d[o + 1] - at.x, _d[o + 3] - at.z).length_squared() < r * r:
					out.append(o)
	return out


func pos(o: int) -> Vector3:
	return Vector3(_d[o + 1], _d[o + 2], _d[o + 3])


## Lage ohne Größe: +Z zeigt aus der Wand heraus, Ursprung unten in der Mitte.
func xf(o: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _d[o + 4]), pos(o))


## Unterkante der Öffnung: Balkontüren stehen 3 cm über dem Balkonboden.
func opening(o: int) -> Transform3D:
	var x := xf(o)
	if name_of(o).begins_with("b_"):
		x.origin.y += 0.03
	return x


func outward(o: int) -> Vector3:
	return Vector3(sin(_d[o + 4]), 0, cos(_d[o + 4]))


## Breite und Höhe der Öffnung eines Fensters (m). Bei einem Balkon die Tür dahinter: Sie steht nur im Shader der Wand (`art` 3 in fassade.gdshader),
## deshalb kommen Breite und Oberkante vom nächsten Fenster derselben Wand und desselben Geschosses.
func size(o: int) -> Vector2:
	if name_of(o).begins_with("b_"):
		if not _doors.has(o):
			var inv := xf(o).affine_inverse()
			var best := Vector2(1.16, 2.25)
			var least := 1e9
			for w in near("win", pos(o), 9.0):
				var q := inv * pos(w)
				if absf(q.z) < 0.3 and q.y > 0.2 and q.y < 1.4 and absf(q.x) < least:
					least = absf(q.x)
					best = Vector2(maxf(size(w).x, 1.1), q.y + size(w).y - 0.03)
			_doors[o] = best
		return _doors[o]
	return Vector2(2.0 * WINDOW.x * _d[o + 5], WINDOW.y * _d[o + 6])


func scale_of(o: int) -> Vector2:
	return Vector2(_d[o + 5], _d[o + 6])


func tint(o: int) -> Color:
	return Color(_d[o + 7], _d[o + 8], _d[o + 9])


## Farbe des Blatts und Höhe der Öffnung einer Haustür.
func door_look(o: int) -> Array:
	return _leaf.get(o, [Color(0.24, 0.14, 0.08), 2.6])


func name_of(o: int) -> String:
	return _names[int(_d[o])]


## 0 gerade, 1 flacher Bogen, 2 Rundbogen
func arch(o: int) -> int:
	var n := name_of(o)
	return 2 if n == "f_bogen" else (1 if n.ends_with("_bogen") else 0)
