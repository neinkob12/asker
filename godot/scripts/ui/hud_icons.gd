class_name HudIcons
extends RefCounted
## Symbole der Anzeigen (Auftrag 56, Strang hud): ein Bogen weißer Formen (`tools/build_hud_icons.py`), im Spiel eingefärbt. Alles
## aus einem Bild, damit viele Symbole in einem Zug gezeichnet werden. Dazu die Silhouetten der Waffen: Sie kommen aus den
## 3D-Modellen (`WeaponModels`), eine neue Waffe hat ihr Symbol also von selbst.

const SHEET := "res://assets/ui/hud_icons.png"
const INDEX := "res://data/hud_icons.json"
## Art des Ladens (`shop_kinds.json`) -> Symbol auf der Karte; alles andere bekommt die Tasche.
const SHOPS := {
	"doener": "food", "imbiss": "food", "pizzeria": "food", "nudel": "food", "restaurant": "food", "metzger": "food", "feinkost": "food",
	"cafe": "coffee", "tee": "coffee", "eis": "ice", "baeckerei": "bread", "kneipe": "beer", "bar": "drink", "club": "drink", "shisha": "drink", "wein": "drink",
	"kiosk": "bottle", "getraenke": "bottle", "supermarkt": "cart", "drogerie": "cart", "kaufhaus": "cart", "apotheke": "pharmacy", "arzt": "pharmacy",
	"sanitaetshaus": "pharmacy", "friseur": "scissors", "bank": "bank", "pfandhaus": "bank", "mode": "shirt", "schuhe": "shirt", "blumen": "flower",
	"buch": "book", "handy": "phone", "hotel": "home",
}
const THROW := {"bottle": "bottle", "can": "can", "stone": "stone", "brick": "brick", "beer": "can", "limo": "bottle", "tin": "can", "cup": "can", "cup_empty": "can"}

const BAKE := Vector2i(256, 256)           # Bildpunkte einer Silhouette

static var _tex: Texture2D
static var _cells := {}
static var _cell := 128.0
static var _cols := 10
static var _shapes := {}                 # Waffe -> {mesh: ArrayMesh, size: Vector2} oder {}


static func _load() -> void:
	if _tex != null:
		return
	_tex = load(SHEET) as Texture2D
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if d is Dictionary:
		_cells = d["icons"]
		_cell = float(d["cell"])
		_cols = int(d["cols"])


static func has(name: String) -> bool:
	_load()
	return _cells.has(name)


static func region(name: String) -> Rect2:
	_load()
	var i := int(_cells.get(name, 0))
	return Rect2(Vector2(i % _cols, floori(float(i) / _cols)) * _cell, Vector2(_cell, _cell))


## Symbol mit Kantenlänge `size` um `center`; darunter derselbe Umriss dunkel und etwas größer (lesbar auf jedem Grund).
static func draw(ci: CanvasItem, name: String, center: Vector2, size: float, color: Color = Color.WHITE, shadow := 0.55) -> void:
	_load()
	if _tex == null:
		return
	var src := region(name)
	if shadow > 0.0:
		var dark := Color(UiStyle.SHADE, shadow * color.a)
		var o := maxf(size * 0.055, 1.0)
		for d in [Vector2(-o, 0), Vector2(o, 0), Vector2(0, -o), Vector2(0, o * 1.7)]:
			ci.draw_texture_rect_region(_tex, Rect2(center - Vector2(size, size) * 0.5 + d, Vector2(size, size)), src, dark)
	ci.draw_texture_rect_region(_tex, Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size)), src, color)


static func for_shop(kind: String) -> String:
	return String(SHOPS.get(kind, "shop"))


# --- Silhouetten der Waffen ---

## Umriss der Waffe von der Seite als flaches Netz (Lauf nach rechts), höchstens 1 breit, Mitte im Ursprung. {} ohne Modell.
static func shape(id: String) -> Dictionary:
	var key := id + ("" if ItemLook.on else "_alt")          # Auftrag 58: Umriss folgt dem Schalter „Neue Gegenstände“
	if _shapes.has(key):
		return _shapes[key]
	var out := {}
	var node: Node3D = WeaponModels.build(id) if WeaponModels.has(id) else null
	if node != null:
		out = shape_of(node)
		node.free()
	_shapes[key] = out
	return out


## Flachgedrückt aus einem beliebigen Modell: jedes Dreieck in die Ebene der längsten Seite gelegt.
static func shape_of(node: Node3D) -> Dictionary:
	var pts: Array = []
	_collect(node, Transform3D.IDENTITY, pts)
	if pts.is_empty():
		return {}
	var box := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		box = box.expand(p)
	# Waffen zeigen nach -Z: das wird rechts; ist das Ding stehend länger als tief, liegt es auf der Seite
	var flat := PackedVector2Array()
	var along_z := box.size.z >= box.size.y * 0.6
	for p in pts:
		flat.append(Vector2(-p.z, -p.y) if along_z else Vector2(p.y, p.x))
	var r := Rect2(flat[0], Vector2.ZERO)
	for v in flat:
		r = r.expand(v)
	var k := 1.0 / maxf(r.size.x, 0.001)
	var verts := PackedVector3Array()
	for v in flat:
		var q := (v - r.get_center()) * k
		verts.append(Vector3(q.x, q.y, 0.0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return {"mesh": m, "size": r.size * k, "baked": null}


static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var here := xf * (n as Node3D).transform if n is Node3D else xf
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		for p in (n as MeshInstance3D).mesh.get_faces():
			out.append(here * p)
	for c in n.get_children():
		_collect(c, here, out)


## Zeichnet die Silhouette in die Fläche `r` (passt sie ein), mit dunklem Rand. Gibt false zurück, wenn es kein Modell gibt.
static func draw_weapon(ci: CanvasItem, id: String, r: Rect2, color: Color = Color.WHITE, tilt := 0.0, shadow := 0.5) -> bool:
	return draw_shape(ci, shape(id), r, color, tilt, shadow)


static func draw_shape(ci: CanvasItem, s: Dictionary, r: Rect2, color: Color, tilt := 0.0, shadow := 0.5) -> bool:
	if s.is_empty():
		return false
	var sz: Vector2 = s["size"]
	var k := minf(r.size.x / sz.x, r.size.y / maxf(sz.y, 0.001))
	var c := r.get_center()
	var dark := Color(UiStyle.SHADE, shadow * color.a)
	var tex := _bake(s)
	var box := Rect2(-Vector2(0.52, 0.52 * BAKE.y / BAKE.x), Vector2(1.04, 1.04 * BAKE.y / BAKE.x))
	for d: Vector2 in [Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(0, -1.6), Vector2(0, 2.6)] if shadow > 0.0 else []:
		ci.draw_set_transform_matrix(Transform2D(tilt, Vector2(k, k), 0.0, c + d))
		ci.draw_texture_rect(tex, box, false, dark)
	ci.draw_set_transform_matrix(Transform2D(tilt, Vector2(k, k), 0.0, c))
	ci.draw_texture_rect(tex, box, false, color)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true


## Einmal mit weichen Kanten in ein kleines Bild gezeichnet: 2D-Netze sind sonst am Rand gezackt.
static func _bake(s: Dictionary) -> Texture2D:
	if s["baked"] != null and is_instance_valid(s["baked"]):
		return (s["baked"] as SubViewport).get_texture()
	var vp := SubViewport.new()
	vp.name = "Silhouette"
	vp.size = BAKE
	vp.disable_3d = true
	vp.transparent_bg = true
	vp.msaa_2d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var n := MeshInstance2D.new()
	n.mesh = s["mesh"]
	n.position = Vector2(BAKE) * 0.5
	n.scale = Vector2.ONE * BAKE.x / 1.04
	vp.add_child(n)
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(vp)
	s["baked"] = vp
	return vp.get_texture()
