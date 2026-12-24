class_name HomeShell
extends RefCounted
## Sammelt Wände, Böden und Decken mit Mustern (shaders/home_surface.gdshader) in ein Netz: ein Draw Call für die ganze Wohnung.
## Dazu Wände mit Öffnungen und die passende Kollision. Auftrag 56, Strang `wohnung`.

enum P { PLASTER, CHECKER, PARQUET, TILES, TERRAZZO, DADO }

static var _mat: ShaderMaterial

var xf := Transform3D.IDENTITY          # Lage der nächsten Teile (die Wohnung steht gedreht im Haus)
var worn := 0.45                        # Spuren der nächsten Teile (0 = wie neu)
var _pos := PackedVector3Array()
var _nor := PackedVector3Array()
var _col := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _idx := PackedInt32Array()


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/home_surface.gdshader")
		_mat.set_shader_parameter("spuren_bild", load(ShopModels.DIR + "spuren.png"))
		_mat.set_shader_parameter("oberflaechen", load(ShopModels.DIR + "oberflaechen.jpg"))
		_mat.set_shader_parameter("relief", load(ShopModels.DIR + "oberflaechen_relief.jpg"))
		_mat.set_shader_parameter("putz", load("res://assets/materials/farbe.jpg"))
		_mat.set_shader_parameter("putz_relief", load("res://assets/materials/flaeche.jpg"))
		HomeRooms.places(_mat)
	return _mat


## Quader von `a` bis `b` (Ecken). `trim` = Höhe von Sockel oder Fliesen (absolut, lokal).
func box(a: Vector3, b: Vector3, pattern: int, color: Color, trim := 0.0) -> void:
	var lo := a.min(b)
	var hi := a.max(b)
	if hi.x - lo.x < 0.004 or hi.y - lo.y < 0.004 or hi.z - lo.z < 0.004:
		return
	var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
			Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	for f: Array in [[1, 5, 6, 2, Vector3.RIGHT], [4, 0, 3, 7, Vector3.LEFT], [3, 2, 6, 7, Vector3.UP], [4, 5, 1, 0, Vector3.DOWN],
			[5, 4, 7, 6, Vector3.BACK], [0, 1, 2, 3, Vector3.FORWARD]]:
		_quad(c[f[0]], c[f[1]], c[f[2]], c[f[3]], f[4], pattern, color, trim)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, pattern: int, color: Color, trim: float) -> void:
	var i := _pos.size()
	for p: Vector3 in [a, b, c, d]:
		_pos.append(xf * p)
		_nor.append(xf.basis * n)
		_col.append(color)
		_uv.append(Vector2(float(pattern), 0.0))
		_uv2.append(Vector2(worn, trim))
	# Godot zeichnet Vorderseiten im Uhrzeigersinn
	var flip := (b - a).cross(c - a).dot(n) < 0.0
	for k: int in ([0, 1, 2, 0, 2, 3] if flip else [0, 2, 1, 0, 3, 2]):
		_idx.append(i + k)


## Freies Viereck (unten von, unten bis, oben bis, oben von) mit eigener Richtung je Ecke: runde Wände, Untersicht der Treppe. `trims` = Höhe des
## Sockels an beiden Enden.
func quad4(p: Array, n: Array, pattern: int, color: Color, trims := [0.0, 0.0]) -> void:
	var a: Vector3 = p[0]
	var i := _pos.size()
	var mid := ((n[0] as Vector3) + (n[1] as Vector3) + (n[2] as Vector3) + (n[3] as Vector3))
	for k in 4:
		_pos.append(xf * (p[k] as Vector3))
		_nor.append((xf.basis * (n[k] as Vector3)).normalized())
		_col.append(color)
		_uv.append(Vector2(float(pattern), 0.0))
		_uv2.append(Vector2(worn, float(trims[0 if k == 0 or k == 3 else 1])))
	var flip := ((p[1] as Vector3) - a).cross((p[2] as Vector3) - a).dot(mid) < 0.0
	for k: int in ([0, 1, 2, 0, 2, 3] if flip else [0, 2, 1, 0, 3, 2]):
		_idx.append(i + k)


## Wandstücke um rechteckige Öffnungen: `lo`, `hi` = Ecken der ganzen Wand, `along` 0 = Wand läuft in x, 2 = in z.
## `openings`: [von, bis, unten, oben] entlang der Wand. Gibt die Quader als [Mitte, Größe] zurück.
static func wall_boxes(lo: Vector3, hi: Vector3, along: int, openings: Array) -> Array:
	var out: Array = []
	var list := openings.duplicate()
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var cur := lo[along]
	var add := func(t0: float, t1: float, y0: float, y1: float) -> void:
		if t1 - t0 < 0.005 or y1 - y0 < 0.005:
			return
		var a := lo
		var b := hi
		a[along] = t0
		b[along] = t1
		a.y = y0
		b.y = y1
		out.append([a, b])
	for o: Array in list:
		add.call(cur, float(o[0]), lo.y, hi.y)
		add.call(float(o[0]), float(o[1]), lo.y, float(o[2]))
		add.call(float(o[0]), float(o[1]), float(o[3]), hi.y)
		cur = float(o[1])
	add.call(cur, hi[along], lo.y, hi.y)
	return out


## Dreieck mit waagerechter Ober- und Unterseite (Boden oder Decke in der Ecke an der Schräge).
func wedge(a: Vector2, b: Vector2, c: Vector2, y0: float, y1: float, pattern: int, color: Color) -> void:
	for e: Array in [[y1, Vector3.UP], [y0, Vector3.DOWN]]:
		var p: Array[Vector3] = []
		for v: Vector2 in [a, b, c]:
			p.append(Vector3(v.x, e[0], v.y))
		_quad(p[0], p[1], p[2], p[2], e[1], pattern, color, 0.0)


static func solid(body: StaticBody3D, a: Vector3, b: Vector3, at := Transform3D.IDENTITY) -> CollisionShape3D:
	var sh := BoxShape3D.new()
	sh.size = (b - a).abs()
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = at * Transform3D(Basis.IDENTITY, (a + b) * 0.5)
	body.add_child(cs)
	return cs


func triangles() -> int:
	return int(_idx.size() / 3.0)


func commit(parent: Node3D, node_name: String, shadows := true) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _pos
	arr[Mesh.ARRAY_NORMAL] = _nor
	arr[Mesh.ARRAY_COLOR] = _col
	arr[Mesh.ARRAY_TEX_UV] = _uv
	arr[Mesh.ARRAY_TEX_UV2] = _uv2
	arr[Mesh.ARRAY_INDEX] = _idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(0, material())
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
