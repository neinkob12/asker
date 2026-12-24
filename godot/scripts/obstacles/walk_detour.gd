class_name WalkDetour
extends RefCounted
## Umweg für Leute, die an einer Terrasse, zwischen Auslage und Hauswand oder in einem Winkel aus Absperrungen festhängen (Auftrag 69,
## docs/hindernisse.md). `WalkBlocks.steer` weicht nur auf anderthalb Meter Sicht aus; wer damit nicht weiterkommt, bekommt von hier einen Weg: ein
## kleines Raster um ihn herum, gefragt wird die Physik (Wände, Autos, Tische) und das Raster der Hindernisse, der Gehweg ist billiger als die
## Straße, das Gleis ist zu. Es rechnet immer nur ein Umweg, über mehrere Bilder verteilt (`BUDGET`).

const CELL := 0.4
const FINE := 0.25                       # findet sich nichts, noch einmal feiner (11 m): schmale Gassen zwischen Tischen
const SIDE := 44                         # Zellen je Kante: 17,6 m, damit auch eine lange Terrasse hineinpasst
const AHEAD := 9.0                       # so weit voraus liegt das Ziel des Umwegs (m)
const BUDGET := 500                      # µs je Physikschritt
const BODY := 0.29
const REACHED := 0.3
const LIFE := 20000                      # ms, danach gilt der Umweg nicht mehr
const STUCK := 2800                      # ms ohne Fortschritt auf dem Umweg: verwerfen
const REST := 4000                       # ms bis zum nächsten Versuch derselben Figur
const OFF_WALK := 6.0                    # Gewicht einer Zelle neben dem Gehweg

static var active: WalkDetour = null
static var stats := {"asked": 0, "found": 0}

var _queue: Array = []                   # Instanz-IDs mit Ziel: [id, Vector3]
var _job := {}


static func now() -> int:
	return floori(Engine.get_physics_frames() * 1000.0 / Engine.physics_ticks_per_second)      # Spielzeit, nicht Wanduhr


## `who` kommt mit Richtung `dir` nicht weiter; `goal` ist sein nächster Wegpunkt
func ask(who: Node3D, dir: Vector3, goal: Vector3) -> void:
	if now() < int(who.get_meta("detour_rest", 0)) or _queue.size() > 6:
		return
	who.set_meta("detour_rest", now() + REST)
	stats["asked"] += 1
	_queue.append([who.get_instance_id(), _ahead(who, dir, goal), CELL])


## Wohin `who` am Ende will (nicht der nächste Wegpunkt); `goal`, wenn er nichts davon weiß
static func target_of(who: Node3D, goal: Vector3) -> Vector3:
	if _led(who):
		return _led_to(who, goal)
	var own: Variant = who.get("path_points")
	if own is PackedVector3Array and not (own as PackedVector3Array).is_empty():
		return own[-1]
	var agent := who.get("agent") as NavigationAgent3D
	return agent.target_position if agent != null else goal


## Führt ihn gerade jemand anderes (Einsatz, Dienst, Überfall)? Dann weiß sein eigener Wegsucher nichts vom Ziel, dort steht noch ein altes.
static func _led(who: Node3D) -> bool:
	return who.get("climber") != null


static func _led_to(who: Node3D, goal: Vector3) -> Vector3:
	var lead: Object = who.get("climber")
	return lead.call("walk_end", goal) if lead.has_method("walk_end") else goal


## Gilt der Auftrag noch, für den der Umweg gerechnet wurde?
static func _errand(who: Node3D) -> Vector3:
	return _led_to(who, Vector3.INF) if _led(who) else who.get("order_target")


## Der Punkt `AHEAD` Meter weiter auf seinem Weg
static func _ahead(who: Node3D, dir: Vector3, goal: Vector3) -> Vector3:
	var pts := PackedVector3Array()
	var i := 0
	var own: Variant = who.get("path_points")
	var agent := who.get("agent") as NavigationAgent3D
	if _led(who):
		pts = NavigationServer3D.map_get_path(agent.get_navigation_map(), who.global_position, _led_to(who, goal), true, agent.navigation_layers)
		i = 1
	elif own is PackedVector3Array and not (own as PackedVector3Array).is_empty():
		pts = own
		i = int(who.get("path_i"))
	elif agent != null:
		# frisch gesucht: Der Weg des Agenten beginnt noch dort, wo er losging, und sein nächster Punkt liegt nach einem Umweg oft hinter ihm
		pts = NavigationServer3D.map_get_path(agent.get_navigation_map(), who.global_position, agent.target_position, true, agent.navigation_layers)
		i = 1
	var at := who.global_position
	var left := AHEAD
	while i < pts.size():
		var d := Vector2(pts[i].x - at.x, pts[i].z - at.z).length()
		if d > left:
			return at.lerp(pts[i], left / d)
		left -= d
		at = pts[i]
		i += 1
	if not pts.is_empty():
		return at
	return goal if Vector2(goal.x - who.global_position.x, goal.z - who.global_position.z).length() < AHEAD else who.global_position + dir * AHEAD


## Richtung auf dem Umweg oder ZERO, wenn es keinen (mehr) gibt
static func follow(who: Node3D) -> Vector3:
	var way: Array = who.get_meta("detour")
	var p := Vector2(who.global_position.x, who.global_position.z)
	var t := now()
	while not way.is_empty() and p.distance_to(way[0]) < REACHED:
		way.pop_front()
	if p.distance_to(who.get_meta("detour_at", Vector2.INF)) > 0.3:
		who.set_meta("detour_at", p)
		who.set_meta("detour_at_t", t)
	if way.is_empty() or who.get("state") != who.get_meta("detour_state") or _moved(_errand(who), who.get_meta("detour_goal")) or t > int(who.get_meta("detour_end", 0)) or t - int(who.get_meta("detour_at_t", t)) > STUCK:
		if way.is_empty():
			var agent := who.get("agent") as NavigationAgent3D
			if agent != null:
				agent.target_position = agent.target_position      # von hier aus neu suchen: Der alte Weg führt zurück zum Punkt im Hindernis
		drop(who)
		who.set_meta("detour_rest", 0)                          # hängt er danach gleich wieder, darf er sofort neu fragen
		return Vector3.ZERO
	var d: Vector2 = ((way[0] as Vector2) - p).normalized()
	return Vector3(d.x, 0.0, d.y)


static func _moved(a: Vector3, b: Vector3) -> bool:
	return a != b and a.distance_to(b) > 0.5             # wer jemandem folgt, dessen Ziel wandert ein wenig


static func drop(who: Node3D) -> void:
	for m: StringName in [&"detour", &"detour_at", &"detour_at_t", &"detour_end", &"detour_state", &"detour_goal", &"watch_best"]:
		if who.has_meta(m):
			who.remove_meta(m)


func clear() -> void:
	_queue.clear()
	_job = {}


func tick() -> void:
	if _job.is_empty():
		if _queue.is_empty():
			return
		var q: Array = _queue.pop_front()
		var v: Variant = instance_from_id(int(q[0]))
		if not is_instance_valid(v) or not (v as Node3D).is_inside_tree():
			return
		_start(v, q[1], q[2])
		return
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < BUDGET:
		if int(_job["i"]) >= SIDE * SIDE:
			_solve()
			return
		_look(int(_job["i"]))
		_job["i"] = int(_job["i"]) + 1


func _start(who: Node3D, goal: Vector3, cell: float) -> void:
	var a := Vector2(who.global_position.x, who.global_position.z)
	var b := Vector2(goal.x, goal.z)
	b = a + (b - a).limit_length(SIDE * cell * 0.6)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, SIDE, SIDE)
	grid.cell_size = Vector2.ONE * cell
	grid.offset = (a + b) * 0.5 - Vector2.ONE * (SIDE - 1) * cell * 0.5
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var shape := CapsuleShape3D.new()
	shape.radius = BODY
	shape.height = 1.2
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = WalkBlocks.WALLS
	_job = {"id": who.get_instance_id(), "a": a, "b": b, "y": who.global_position.y, "grid": grid, "q": q, "i": 0, "space": who.get_world_3d().direct_space_state,
			"blocks": WalkBlocks.within(grid.offset, grid.offset + Vector2.ONE * SIDE * cell), "goal": goal}


func _look(i: int) -> void:
	var grid: AStarGrid2D = _job["grid"]
	var c := Vector2i(i % SIDE, floori(i / float(SIDE)))
	var p := grid.offset + Vector2(c) * grid.cell_size.x
	var air := BODY if grid.cell_size.x > FINE else 0.1      # im zweiten Versuch streift er notfalls einen Stuhl (Stühle haben keinen Körper), statt für immer zu stehen
	for e: PackedFloat32Array in _job["blocks"]:
		if Geometry2D.get_closest_point_to_segment(p, Vector2(e[0], e[1]), Vector2(e[2], e[3])).distance_to(p) < e[4] + air:
			grid.set_point_solid(c)
			return
	var at := Vector3(p.x, float(_job["y"]), p.y)
	var q: PhysicsShapeQueryParameters3D = _job["q"]
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.95, 0))
	if not (_job["space"] as PhysicsDirectSpaceState3D).intersect_shape(q, 1).is_empty():
		grid.set_point_solid(c)
	elif not NavPoints.on_walk(at):
		if Crossings.active != null and Crossings.active.in_clearance(at):
			grid.set_point_solid(c)
		else:
			grid.set_point_weight_scale(c, OFF_WALK)


func _solve() -> void:
	var job := _job
	_job = {}
	var v: Variant = instance_from_id(int(job["id"]))
	if not is_instance_valid(v):
		return
	var who := v as Node3D
	var grid: AStarGrid2D = job["grid"]
	var from := _free_near(grid, Vector2(who.global_position.x, who.global_position.z), 3)
	var to := _free_near(grid, job["b"], 8)
	var way := PackedVector2Array() if from.x < 0 or to.x < 0 else grid.get_point_path(from, to)
	if way.size() < 2:
		if grid.cell_size.x > FINE:
			_queue.push_front([job["id"], job["goal"], FINE])
		return
	# Zacken heraus: nur die Punkte, an denen sich die Richtung ändert
	var out: Array = []
	for i in way.size():
		if i == 0 or i == way.size() - 1 or not (way[i] - way[i - 1]).is_equal_approx(way[i + 1] - way[i]):
			out.append(way[i])
	who.set_meta("detour", out)
	who.set_meta("detour_end", now() + LIFE)
	who.set_meta("detour_at", Vector2.INF)
	who.set_meta("detour_at_t", now())
	who.set_meta("detour_state", who.get("state"))              # anderer Auftrag, Flucht oder Stehenbleiben: Der Umweg ist hinfällig
	who.set_meta("detour_goal", _errand(who))
	stats["found"] += 1


static func _free_near(grid: AStarGrid2D, p: Vector2, rings: int) -> Vector2i:
	var c := Vector2i(((p - grid.offset) / grid.cell_size.x).round()).clamp(Vector2i.ZERO, Vector2i.ONE * (SIDE - 1))
	var best := Vector2i(-1, -1)
	var best_d := INF
	for x in range(maxi(c.x - rings, 0), mini(c.x + rings, SIDE - 1) + 1):
		for y in range(maxi(c.y - rings, 0), mini(c.y + rings, SIDE - 1) + 1):
			var d := Vector2(Vector2i(x, y) - c).length()
			if d < best_d and not grid.is_point_solid(Vector2i(x, y)):
				best_d = d
				best = Vector2i(x, y)
	return best
