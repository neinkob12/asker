class_name AnprallSystem
extends Node
## Alles, wogegen man fahren kann, antwortet (Auftrag 69, docs/anprall.md): Wände, Bäume, Hecken, parkende Autos, Wartehäuschen, Automaten; danach
## sperrt ein Trupp ab und flickt es bis zum nächsten Morgen. Teile aus `AnprallBalance.PARTS`, jeder darf fehlen und kann haben:
##   setup(sys), tick(delta) jedes Bild, step(delta, cars) jeder Physikschritt, clear(), cheats(add, place), settle(ort): was an `ort` kaputt ist, reparieren
## Abschalten: `-- --anprall=0`, nur einzelne Teile: `-- --anprall=walls,trees`. Nichts davon steht im Spielstand.

const B := preload("res://scripts/anprall/anprall_balance.gd")

var game: Node
var fx: AnprallFx
var parts := {}                          # Kurzname -> Node
var cost := {}                           # geglättete Zeit je Bild in µs
var peak := {}
var _spent := {}


func setup(g: Node) -> void:
	game = g
	var args: Dictionary = g.get("args") if g.get("args") != null else {}
	var want := String(args.get("anprall", "all"))
	if want == "0":
		return
	fx = AnprallFx.new()
	fx.name = "Effekte"
	add_child(fx)
	for key: String in B.PARTS:
		if want not in ["all", "1"] and not want.split(",").has(key) or not ResourceLoader.exists(B.PARTS[key]):
			continue
		var node: Node = (load(B.PARTS[key]) as GDScript).new()
		node.name = "Anprall_%s" % key
		add_child(node)
		parts[key] = node
		cost[key] = 0.0
		peak[key] = 0.0
		_spent[key] = 0.0
		node.call("setup", self)
	Events.on("cheats_collect", _on_cheats)
	Events.on("game_loaded", _on_loaded)
	GameState.register_section("anprall", func() -> Dictionary: return {}, func(_d: Dictionary) -> void: clear(), clear)


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats)
	Events.off("game_loaded", _on_loaded)


func _on_loaded(_d: Dictionary) -> void:
	clear()


func clear() -> void:
	for key: String in parts:
		if parts[key].has_method("clear"):
			parts[key].call("clear")
	fx.clear()


## Der Spieler zu Fuß oder sein Wagen
func eye() -> Vector3:
	return game.player_pos()


func near(p: Vector3, reach: float) -> bool:
	return p.distance_squared_to(eye()) < reach * reach


func in_view(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p)


func other(id: String) -> Node:
	return (game.get("systems") as Dictionary).get(id)


func masts() -> ObstaclePoles:
	var o := other("obstacles")
	return o.get("masts") as ObstaclePoles if o != null else null


func wreck_fx() -> WreckFx:
	var o := other("obstacles")
	return o.get("fx") as WreckFx if o != null else null


## Fahrbare Autos in Reichweite des Spielers
func cars() -> Array:
	var out: Array = []
	var own: Variant = game.get("vehicles")
	if own is Node:
		for c in (own as Node).get_children():
			if c is Vehicle and near((c as Vehicle).global_position, 120.0):
				out.append(c)
	return out


## Andere Systeme hören mit: Ein Ding ist getroffen worden.
func tell(kind: String, pos: Vector3, dir: Vector3, speed: float, by: String) -> void:
	Events.send("anprall", {"kind": kind, "pos": pos, "dir": dir, "speed": speed, "by": by})


## Ein Fall für den Bautrupp; `fix` stellt alles wieder her.
func report(kind: String, pos: Vector3, fix: Callable) -> void:
	if parts.has("crew"):
		parts["crew"].call("report", kind, pos, fix)


func say(who: String, lines: Array, ped: Pedestrian) -> bool:
	var feel := other("feel")
	if feel == null or not near(ped.global_position, 14.0) or not feel.call("quiet"):
		return false
	feel.call("say", who, lines[randi() % lines.size()], ped)
	return true


func _physics_process(delta: float) -> void:
	var list := cars()
	for key: String in parts:
		if parts[key].has_method("step"):
			var t0 := Time.get_ticks_usec()
			parts[key].call("step", delta, list)
			_spent[key] = float(_spent[key]) + Time.get_ticks_usec() - t0


func _process(delta: float) -> void:
	for key: String in parts:
		var t0 := Time.get_ticks_usec()
		if parts[key].has_method("tick"):
			parts[key].call("tick", delta)
		var us := float(_spent[key]) + Time.get_ticks_usec() - t0
		_spent[key] = 0.0
		cost[key] = lerpf(float(cost[key]), us, 0.02)
		peak[key] = maxf(float(peak[key]), us)


func _on_cheats(d: Dictionary) -> void:
	for key: String in parts:
		if parts[key].has_method("cheats"):
			parts[key].call("cheats", d["add"], d["place"])


## Die Instanz an `pos` in den MultiMeshes unter `root`, deren Name mit `prefix` beginnt und auf die Zelle endet: [[MultiMesh, Nummer, Lage] …]
static func instances(root: Node, prefix: String, pos: Vector3) -> Array:
	var out: Array = []
	if root == null:
		return out
	var ck := StreamCells.key_of(pos, StreamBalance.CELL)
	var tail := "_%d_%d" % [ck.x, ck.y]
	for n in root.get_children():
		if n is MultiMeshInstance3D and String(n.name).begins_with(prefix) and String(n.name).ends_with(tail):
			var mm := (n as MultiMeshInstance3D).multimesh
			var i := ObstaclePoles._instance_at(mm, pos, 0.05)
			if i >= 0:
				out.append([mm, i, mm.get_instance_transform(i), (n as MultiMeshInstance3D).material_override, n])
	return out
