class_name GripStore
extends RefCounted
## Gerechnete Griffe der Hände zwischen den Programmläufen (Auftrag 56, Leistung): Alle Griffe zusammen kosten beim Laden rund eine halbe
## Sekunde, das Ergebnis ist aber immer dasselbe. Gemerkt wird jeder Griff unter einer Prüfsumme aus allem, was in die Rechnung eingeht
## (Formen des Gegenstands, Vorgaben, Handskelett, Quelltext des Rechners). Ändert sich davon etwas, passt die Prüfsumme nicht mehr und
## der Griff wird neu gerechnet; niemand muss die Datei pflegen. Fehlt sie oder ist sie kaputt, wird einfach gerechnet.

const PATH := "user://griffe.bin"
const MAX_ENTRIES := 200                 # alte Stände fliegen dann alle zusammen hinaus

static var _data: Dictionary = {}
static var _loaded := false
static var _dirty := false
static var _solver := ""
static var hits := 0
static var misses := 0


static func key_of(sk: Skeleton3D, side: int, shapes: Array, spec: Dictionary) -> String:
	if _solver == "":
		var src := (load("res://scripts/hand_grip.gd") as GDScript).source_code
		if src == "":                         # im exportierten Spiel liegt kein Quelltext bei: dort zählt die Datei des Programms
			src = "%s|%d" % [OS.get_executable_path(), FileAccess.get_modified_time(OS.get_executable_path())]
		_solver = src.md5_text()
	var rests: Array = []
	for b in sk.get_bone_count():
		rests.append(sk.get_bone_rest(b))
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(var_to_bytes([_solver, side, shapes, spec, rests]))
	if HandStyle.flag("asset") and HandMesh.asset().has("radii"):
		ctx.update(var_to_bytes(HandMesh.asset()["radii"]))         # feinere Hand: gleiche Gelenke, andere Fingerdicke
		if HandStyle.flag("real"):
			ctx.update(var_to_bytes(HandMesh.asset()["chains"]))
	return ctx.finish().hex_encode()


## {pose, miss} oder leer.
static func find(key: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		var f := FileAccess.open(PATH, FileAccess.READ)
		var v: Variant = f.get_var() if f != null and f.get_length() > 4 else null
		if v is Dictionary:
			_data = v
	var e: Variant = _data.get(key)
	if e is Dictionary and (e as Dictionary).get("pose") is PackedFloat32Array and (e as Dictionary).get("miss") is PackedFloat32Array:
		hits += 1
		return e
	misses += 1
	return {}


static func put(key: String, pose: PackedFloat32Array, miss: PackedFloat32Array) -> void:
	if _data.size() >= MAX_ENTRIES:
		_data.clear()
	_data[key] = {"pose": pose, "miss": miss}
	_dirty = true


static func save() -> void:
	if not _dirty:
		return
	_dirty = false
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_var(_data)
