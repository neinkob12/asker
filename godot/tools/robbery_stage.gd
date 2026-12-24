extends RefCounted
## Bühne für `film_robbery` und `check_robbery`: ein Ladenraum ohne Stadt mit echtem Verkäufer, Wegenetz und Kasse, dazu ein stiller
## Spieler (nur sein Ort zählt). Erst nach dem ersten Bild laden (`load`), vorher kennt Godot die Autoloads nicht.

var tree: SceneTree
var room: Node3D
var info: Dictionary
var clerk: Pedestrian
var grid: ShopGrid
var act: TillAct
var interior := ""
var size := 0.0                          # Körpergröße (Maßstab), 0 = wie im Spiel


## `shop` = Datensatz aus `ShopKinds.shops()`, `body` = Samen der Person (−1: wie im Spiel je Laden fest).
static func make(t: SceneTree, shop: Dictionary, body := -1, size := 0.0) -> RefCounted:
	var s: RefCounted = (load("res://tools/robbery_stage.gd") as GDScript).new()
	s.tree = t
	s.size = size
	s._build(shop, body)
	return s


func _build(shop: Dictionary, body: int) -> void:
	var id := String(shop["id"])
	interior = ShopKinds.interior(shop, ShopKinds.def_of(shop))
	RoomKit.plan_thread = OS.get_thread_caller_id()
	if RoomPlan.all().has(id):
		RoomKit.plan = RoomPlan.of(id).duplicate()
		for k: String in ["x", "y", "z", "yaw"]:
			RoomKit.plan[k] = 0.0
	room = Node3D.new()
	tree.root.add_child(room)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) + int(RoomPlan.of(id).get("salt", 0))
	var accent := Color(String((ShopKinds.def_of(shop)["sign"] as Dictionary)["bg"]))
	info = (load("res://scripts/shops/interiors/rooms.gd") as GDScript).build(interior, room, String(shop.get("title", "")), rng, accent)
	RoomKit.plan = {}
	_floor()
	grid = ShopGrid.new(float(info["w"]), float(info["d"]), room.global_transform)
	grid.outline = RoomPlan.of(id).get("poly2", PackedVector2Array())
	clerk = Pedestrian.new()
	room.add_child(clerk)
	var outfit := ClerkLook.outfit(interior, id, accent).duplicate(true)
	if size > 0.0:
		(outfit["look"] as Dictionary)["scale"] = size
	clerk.setup(body if body >= 0 else absi(hash(id)) % 100000, outfit, "dealer")
	clerk.remove_from_group("pedestrians")
	clerk.add_to_group("clerks")
	clerk.global_position = (info["clerk"] as Vector3) + Vector3(0, 0.02, 0)
	clerk.look_yaw = float(info["clerk_yaw"])
	clerk.stand_still(false)
	clerk.model.rotation.y = clerk.look_yaw
	clerk.begin_act("idle")
	clerk.act_time = 1.0e9
	ClerkWork.attach(clerk, interior, info)


## Straße: eine Person auf leerem Boden, schaut nach +Z.
static func street(t: SceneTree, seed_value: int, extra := {}) -> RefCounted:
	var s: RefCounted = (load("res://tools/robbery_stage.gd") as GDScript).new()
	s.tree = t
	s.room = Node3D.new()
	t.root.add_child(s.room)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	s.room.add_child(ground)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.9, 0.5, 0)
	light.light_energy = 0.9
	s.room.add_child(light)
	s._floor()
	var p := Pedestrian.new()
	s.room.add_child(p)
	p.setup(seed_value, extra, "civil")
	p.global_position = Vector3(0, 0.02, 0)
	p.look_yaw = 0.0
	p.model.rotation.y = 0.0
	p.stand_still(false)
	s.clerk = p
	return s


func hold_up(from: Vector3, plan := "", spot := "", seconds := ActionsBalance.ROB_TIME) -> PurseAct:
	clerk.threaten(from)
	var a := PurseAct.new()
	a.force_plan = plan
	a.force_from = spot
	a.begin(clerk, plan == "fight", seconds)
	return a


func _floor() -> void:
	var floor_body := StaticBody3D.new()              # der Boden der Läden gehört sonst zum Haus
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 1, 60)
	cs.shape = bs
	cs.position.y = -0.5
	floor_body.add_child(cs)
	room.add_child(floor_body)


## Der Überfall beginnt. `from` = Ort des Spielers (Raum).
func rob(from: Vector3, temper := "", count := 16) -> TillAct:
	clerk.threaten(from)
	act = TillAct.new()
	act.begin(clerk, info["till"], room, grid, count)
	if temper != "":
		act.temper = temper
		act.fear = TillAct.FEAR[temper]
		act.pressed = temper != "stubborn"
	act.set_rate(1.0)
	return act


## Wo ein Kunde vor der Kasse steht (Raum).
func customer() -> Vector3:
	var t: Dictionary = info["till"]
	var at: Vector3 = t["at"]
	var pad: Vector3 = (t["pads"][0] as Array)[0]
	return Vector3((at.x + pad.x) * 0.5, 0.0, (at.z + pad.z) * 0.5) + Vector3(0, 0, 1.25).rotated(Vector3.UP, float(t.get("yaw", 0.0)))


func clear() -> void:
	room.free()
