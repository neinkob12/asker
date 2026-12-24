class_name PlatzMoebel
extends Node3D
## Auslagen, Tische und Stühle am Vorzeige-Platz mit neuer Form (Auftrag 68, tools/platz/build_moebel.py). Es sind nur Bilder: Körper, Kästen,
## Gäste und Obstkisten zum Mitnehmen bleiben die alten (`ShopFronts`, `FrontThings`, `PhysProps`). Das alte Netz wird unsichtbar, solange das neue
## daran hängt; beim Ausschalten ist alles wie vorher.

const DATA := "res://data/platz_moebel.bin"
const CENTER := Vector3(-3.0, 0.0, 18.0)
const REACH := 90.0                       # m um die Platzmitte
const SEE := 62.0                         # m Sichtweite (Obst und Kleinteile), Tische und Stühle weiter
const FRUITS := {"apfel": 0x3024CE, "orange": 0x228AE8, "zitrone": 0x3EC4DE, "limette": 0x38A67A, "granat": 0x603470, "avocado": 0x3A7C4A}      # 0xBBGGRR

static var meshes := {}                   # Name -> Netz
static var mat: ShaderMaterial

var game: Node
var shops: ShopFronts
var _task := -1
var _fresh: Array = []
var _on := false
var _goods: Array = []                    # {"old", "parts": [[Knoten, Kasten]], "crates": [[Knoten, Nummer]]}
var _loose: Array = []                    # {"body", "old", "new", "crates"}
var _pieces: Array = []                   # {"piece", "mm", "nr", "shown", "tone"}
var _multi: Array[MultiMeshInstance3D] = []
var _linked := false


func setup(g: Node) -> void:
	game = g


func apply(on: bool) -> void:
	_on = on
	if on and _task == -1 and meshes.is_empty():
		_task = PoolWait.add(PlatzFronten._build.bind(DATA, _fresh), "Platz: Möbel")
	if not on:
		_undress()


func finish() -> void:
	if _task != -1:
		PoolWait.done(_task)
		_task = -1
		PlatzFronten.step(_fresh, INF)
		for d: Array in _fresh:
			meshes[d[0]] = d[2]
		_fresh.clear()
	material()


static func material() -> ShaderMaterial:
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load("res://shaders/platz/moebel.gdshader")
		mat.set_shader_parameter("farbe", load("res://assets/platz/strasse/moebel_farbe.webp"))
		mat.set_shader_parameter("flaeche", load("res://assets/platz/strasse/moebel_flaeche.webp"))
	return mat


func tick(_delta: float) -> void:
	if _task != -1:
		if WorkerThreadPool.is_task_completed(_task) and PlatzFronten.step(_fresh):
			finish()
		return
	if not _on or meshes.is_empty():
		return
	if shops == null:
		shops = get_tree().get_first_node_in_group(ShopFronts.GROUP) as ShopFronts
		if shops == null:
			return
	if not _linked:
		_link()
	if _pieces.is_empty():
		_furnish()
	for n in get_tree().get_nodes_in_group("front_goods"):
		var old := n.get_parent() as MeshInstance3D
		if old != null and not old.has_meta("platz_neu") and _flat(old.global_position) < REACH:
			_dress_goods(old, n as StaticBody3D)
	_follow()


static func _flat(p: Vector3) -> float:
	return Vector2(p.x - CENTER.x, p.z - CENTER.z).length()


func _link() -> void:
	var things := get_tree().get_first_node_in_group("front_things")
	if things == null:
		return                               # kommt vielleicht noch
	_linked = true
	things.child_entered_tree.connect(func(n: Node) -> void: _dress_loose.call_deferred(n.get_instance_id()))
	var props := game.get("physprops") as Node
	if props != null:
		props.child_entered_tree.connect(func(n: Node) -> void: _dress_piece.call_deferred(n.get_instance_id()))


func _mesh_node(what: String, at: Transform3D, parent: Node, see := SEE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = meshes[what]
	mi.material_override = material()
	mi.transform = at
	mi.visibility_range_end = see
	parent.add_child(mi)
	return mi


# --- Auslagen ---

static func stand_mesh(kind: String, seed_nr: int) -> String:
	match kind:
		"board":
			return "board%d" % (absi(seed_nr) % 3)
		"crates", "fruit":
			return "unter_" + kind
	return kind if meshes.has(kind) else ""


## Welches Obst passt zur Farbe der alten Kiste?
static func fruit_of(variant: int) -> String:
	var best := "apfel"
	var gap := INF
	for k: String in FRUITS:
		var c: int = FRUITS[k]
		var d := 0.0
		for s: int in [0, 8, 16]:
			d += pow(float((c >> s & 255) - (variant >> s & 255)), 2.0)
		if d < gap:
			gap = d
			best = k
	return best


func _dress_goods(old: MeshInstance3D, solid: StaticBody3D) -> void:
	var key := String(solid.get_meta("front_goods"))
	var e := {"old": old, "parts": [], "crates": []}
	old.set_meta("platz_neu", true)
	for cs: CollisionShape3D in solid.get_children():
		var kind := FrontThings.stand_kind((cs.shape as BoxShape3D).size)
		var what := stand_mesh(kind, hash(key))
		if what == "":                       # etwas, das es neu nicht gibt: Dann bleibt die ganze Auslage alt
			for p: Array in e["parts"]:
				(p[0] as Node).queue_free()
			return
		(e["parts"] as Array).append([_mesh_node(what, Transform3D(cs.transform.basis, Vector3(cs.position.x, ShopFronts.FLOOR, cs.position.z)), old), cs])
	var list := shops.crates_of(key)
	for i in list.size():
		(e["crates"] as Array).append([_mesh_node("kiste_" + fruit_of(int(list[i]["variant"])), list[i]["xf"], old, SEE * 0.6), i])
	old.layers = 0
	_goods.append(e)


func _dress_loose(id: int) -> void:
	var b := instance_from_id(id) as RigidBody3D
	if not _on or b == null or not b.is_inside_tree() or not b.is_in_group("front_loose") or _flat(b.global_position) > REACH + 6.0:
		return
	var seed_nr := 0
	var best := 0.6
	for e: Dictionary in _goods:
		for p: Array in e["parts"]:
			var d := (p[0] as Node3D).global_position.distance_to(b.global_position)
			if d < best:
				best = d
				seed_nr = hash(String((p[1] as Node).get_parent().get_meta("front_goods")))
	var what := stand_mesh(String(b.get("kind")), seed_nr)
	if what == "":
		return
	var old := b.get_child(1) as MeshInstance3D
	var entry := {"body": b, "old": old, "new": [_mesh_node(what, Transform3D.IDENTITY, b)], "crates": []}
	for c: Dictionary in b.get("crates"):
		(entry["crates"] as Array).append(_mesh_node("kiste_" + fruit_of(int(c["variant"])), c["xf"], b))
	old.layers = 0
	_loose.append(entry)


# --- Tische und Stühle ---

func _table(p: Dictionary) -> String:
	var at := (p["xf"] as Transform3D).origin
	return ["tisch_holz", "tisch_dunkel", "tisch_hell"][absi(hash(Vector2i(floori(at.x / 9.0), floori(at.z / 9.0)))) % 3]      # vor einem Lokal sind alle gleich


func _look(p: Dictionary) -> String:
	return "stuhl" if p["kind"] == "chair" else _table(p)


const CHAIR := Transform3D(Basis(Vector3(0.88, 0, 0), Vector3(0, 0.98, 0), Vector3(0, 0, 0.88)), Vector3(0, 0, -0.03))


func _place_of(p: Dictionary) -> Transform3D:
	return CHAIR if p["kind"] == "chair" else Transform3D.IDENTITY


func _furnish() -> void:
	var lists := {}
	for p: Dictionary in shops.pieces:
		if _flat((p["xf"] as Transform3D).origin) < REACH:
			(lists.get_or_add(_look(p), []) as Array).append(p)
	for what: String in lists:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[what]
		mm.instance_count = (lists[what] as Array).size()
		var node := MultiMeshInstance3D.new()
		node.name = what.capitalize()
		node.multimesh = mm
		node.material_override = material()
		add_child(node)
		_multi.append(node)
		for i in mm.instance_count:
			var p: Dictionary = lists[what][i]
			mm.set_instance_color(i, Color.WHITE)
			_pieces.append({"piece": p, "mm": mm, "nr": i, "shown": null})
			shops.replace_piece(p, true)


func _dress_piece(id: int) -> void:
	var n := instance_from_id(id) as Node3D
	if not _on or n == null or not n.is_inside_tree():
		return
	for e: Dictionary in (game.get("physprops") as PhysProps).front_entries:
		if e["body"] == n or e["still"] == n:
			if _flat((e["front"]["xf"] as Transform3D).origin) >= REACH:
				return
			var old := n as MeshInstance3D
			if old == null:
				for c in n.get_children():
					if c is MeshInstance3D:
						old = c
						break
			if old != null:
				var fresh := _mesh_node(_look(e["front"]), _place_of(e["front"]), n)
				old.layers = 0
				_loose.append({"body": n, "old": old, "new": [fresh], "crates": []})
			return


## Hält das neue Bild am alten Zustand: weggenommene Kisten, losgerissene Ständer, verrückte Stühle.
func _follow() -> void:
	for i in range(_goods.size() - 1, -1, -1):
		var e: Dictionary = _goods[i]
		if not is_instance_valid(e["old"]):
			_goods.remove_at(i)
			continue
		var taken: Array = (e["old"] as Node).get_meta("taken", [])
		var out := {}
		for p: Array in e["parts"]:
			(p[0] as Node3D).visible = not (p[1] as CollisionShape3D).disabled
			if (p[1] as CollisionShape3D).disabled:
				out[p[1]] = true
		for c: Array in e["crates"]:
			var node := c[0] as MeshInstance3D
			var gone := taken.has(c[1])
			for cs: CollisionShape3D in out:
				gone = gone or absf(node.position.x - cs.position.x) < (cs.shape as BoxShape3D).size.x * 0.5
			node.visible = not gone
	for i in range(_loose.size() - 1, -1, -1):
		var e: Dictionary = _loose[i]
		if not is_instance_valid(e["body"]):
			_loose.remove_at(i)
		elif not (e["crates"] as Array).is_empty() and (e["body"].get("crates") as Array).is_empty():
			for c: Node in e["crates"]:
				c.queue_free()
			(e["crates"] as Array).clear()
	for e: Dictionary in _pieces:
		var p: Dictionary = e["piece"]
		var stands := not bool(p["hidden"])
		if e["shown"] != stands:
			e["shown"] = stands
			var xf := (p["xf"] as Transform3D) * _place_of(p)
			(e["mm"] as MultiMesh).set_instance_transform(e["nr"], xf if stands else Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))


func _undress() -> void:
	for e: Dictionary in _goods:
		if is_instance_valid(e["old"]):
			(e["old"] as MeshInstance3D).layers = 1
			(e["old"] as Node).remove_meta("platz_neu")
			for p: Array in (e["parts"] as Array) + (e["crates"] as Array):
				(p[0] as Node).queue_free()
	for e: Dictionary in _loose:
		if is_instance_valid(e["body"]):
			(e["old"] as MeshInstance3D).layers = 1
			for n: Node in (e["new"] as Array) + (e["crates"] as Array):
				n.queue_free()
	for e: Dictionary in _pieces:
		shops.replace_piece(e["piece"], false)
	for n in _multi:
		n.queue_free()
	_goods.clear()
	_loose.clear()
	_pieces.clear()
	_multi.clear()


func check() -> Array[String]:
	finish()
	tick(0.0)
	var out: Array[String] = []
	for k: String in FrontThings.B.STANDS:
		if k != "stack" and stand_mesh(k, 0) == "":
			out.append("Möbel: kein neues Netz für die Auslage %s" % k)
	if _on and shops != null and _pieces.size() < 60:
		out.append("Möbel: nur %d Tische und Stühle" % _pieces.size())
	return out


func _exit_tree() -> void:
	if _task != -1:
		PoolWait.done(_task)
		_task = -1
