class_name WheelForm
extends RefCounted
## Form des Auswahlrads. Eine Form liefert nur Umrisse und Zierlinien um den Ursprung, gezeichnet und bedient wird in `WheelView` und
## `wheel_system.gd`; die Bedienung ist deshalb in jeder Form gleich (es zählt die Richtung der Maus). Umrisse werden je Fächerzahl einmal
## gerechnet und behalten. Neue Form: eigene Datei daneben, Eintrag in `ALL`; `tools/check_look.gd` prüft Fläche und Lesbarkeit.

const ALL := {
	"turm": ["1", "Torturm", "res://scripts/ui/wheel_forms/form_turm.gd"],
	"kranz": ["2", "Kölschkranz", "res://scripts/ui/wheel_forms/form_kranz.gd"],
	"gully": ["3", "Gullydeckel", "res://scripts/ui/wheel_forms/form_gully.gd"],
}
const DEFAULT := "turm"
const GAP := 0.022                       # halber Spalt zwischen den Fächern (Bogenmaß)

static var _made := {}

var id := DEFAULT
var inner := 146.0                       # Radius der freien Mitte (Name, Munition, Werte)
var outer := 262.0                       # Rand der Fläche ohne Zier
var tip := 273.0                         # weitester Punkt der Form
var item_r := 204.0                      # Abstand der Symbole von der Mitte
var _cache := {}                         # Fächerzahl -> Array aus `segment`
var _frame: ArrayMesh


static func get_form(which: String) -> WheelForm:
	if not ALL.has(which):
		which = DEFAULT
	if not _made.has(which):
		_made[which] = (load(String(ALL[which][2])) as GDScript).new()
		(_made[which] as WheelForm).id = which
	return _made[which]


## Kennung zu Nummer, Kennung oder Name; "" wenn es sie nicht gibt.
static func find(what: String) -> String:
	for k: String in ALL:
		if what.to_lower() in [k, String(ALL[k][0]), String(ALL[k][1]).to_lower()]:
			return k
	return ""


static func labels() -> Array:
	return ALL.values().map(func(e: Array) -> String: return "%s %s" % [e[0], e[1]])


## Fach `i` von `n`: {mid, points (Umriss), all (Netz aus Umriss und Zier), edge (nur Umriss), zier (nur Zier)}.
func segment(i: int, n: int) -> Dictionary:
	if not _cache.has(n):
		var all := []
		for k in n:
			var mid := -PI * 0.5 + TAU * k / n
			var pts := outline(mid, PI / n - GAP)
			var closed := pts.duplicate()
			closed.append(pts[0])
			var paths := decor(mid, PI / n - GAP)
			all.append({"mid": mid, "points": pts, "all": strokes([closed] + paths), "edge": strokes([closed]), "zier": strokes(paths)})
		_cache[n] = all
	return _cache[n][i]


## Umriss eines Fachs um die Richtung `mid` mit halber Breite `half` (Bogenmaß).
func outline(_mid: float, _half: float) -> PackedVector2Array:
	return PackedVector2Array()


## Zierlinien eines Fachs (Linienzüge; geschlossen, wenn Anfang und Ende gleich sind). Sie dürfen Symbol und Zahl nicht kreuzen.
func decor(_mid: float, _half: float) -> Array:
	return []


## Was fest hinter den Fächern steht (Rahmen, Nabe) als Linienzüge.
func frame() -> Array:
	return []


func frame_mesh() -> ArrayMesh:
	if _frame == null:
		_frame = strokes(frame())
	return _frame


# --- Hilfen ---

static func arc(center: Vector2, r: float, from: float, to: float, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		out.append(center + Vector2.from_angle(lerpf(from, to, float(i) / steps)) * r)
	return out


## Innerer Bogen von rechts nach links, schließt einen Umriss.
func _close(out: PackedVector2Array, mid: float, half: float) -> PackedVector2Array:
	for i in range(14, -1, -1):
		out.append(Vector2.from_angle(mid - half + 2.0 * half * i / 14.0) * inner)
	return out


## Linienzüge als ein flaches Netz mit weichen Rändern: ein Zeichenaufruf für viele Linien, ohne Perlen an den Stößen (die entstehen, wenn
## sich durchscheinende Stücke überlappen).
static func strokes(paths: Array, core := 0.45, soft := 0.9) -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for path: PackedVector2Array in paths:
		var n := path.size()
		if n < 2:
			continue
		var closed := path[0].is_equal_approx(path[n - 1])
		var start := verts.size()
		for i in n:
			var before := path[i - 1] if i > 0 else (path[n - 2] if closed else path[0])
			var after := path[i + 1] if i < n - 1 else (path[1] if closed else path[n - 1])
			var d0 := (path[i] - before).normalized()
			var d1 := (after - path[i]).normalized()
			if d0 == Vector2.ZERO:
				d0 = d1
			if d1 == Vector2.ZERO:
				d1 = d0
			var nrm := (d0 + d1).orthogonal().normalized() if (d0 + d1).length() > 0.01 else d1.orthogonal()
			nrm *= 1.0 / maxf(nrm.dot(d1.orthogonal()), 0.5)          # Gehrung, an spitzen Ecken begrenzt
			for e: Array in [[-core - soft, 0.0], [-core, 1.0], [core, 1.0], [core + soft, 0.0]]:
				var v := path[i] + nrm * float(e[0])
				verts.append(Vector3(v.x, v.y, 0.0))
				cols.append(Color(1, 1, 1, e[1]))
			if i > 0:
				var a := start + (i - 1) * 4
				for k in 3:
					idx.append_array([a + k, a + k + 1, a + k + 4, a + k + 1, a + k + 5, a + k + 4])
	if verts.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
