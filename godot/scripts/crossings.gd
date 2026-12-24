class_name Crossings
extends Node3D
## Leute über die Straße (Auftrag 56). Kennt die Übergänge (data/crossings.json, tools/build_street_net.py) und beantwortet zwei Fragen:
## „Darf ich jetzt gehen?“ (`may_go`: Kommt ein Auto, das nicht mehr anhalten kann? Kommt eine Bahn?) und „Kommt gleich eine Bahn?“
## (`rail_wait`). Wer geht, hält seine Strecke frei: Sie steht als Hindernis in der Gruppe `road_obstacles`, der Verkehr hält davor.
## Verkehr und Bahn sind Systeme und dürfen fehlen, sie werden nur über Methoden gefragt (`TrafficSystem.can_cross`, `TramSystem.blocked_in`).
## Stellwerte in `ActorBalance` (`CROSS_...`). Die Bewegung selbst steht in `Pedestrian` (`_do_cross`).

const CELL := 32.0
const HALF_WIDTH := 1.1                  # halbe Breite der freigehaltenen Strecke

static var active: Crossings             # die Übergänge der laufenden Welt (oder null)

var list: Array = []                     # {"a": Vector3, "b": Vector3, "road": bool, "rail": bool}
var stats := {"started": 0, "done": 0, "gave_up": 0, "yielded": 0, "wished": 0, "no_tram": 0, "no_car": 0}      # die letzten beiden: so oft hieß es „noch nicht“
var game: Node
var _rail_shut := {}                     # Übergang -> bis dahin sperrt ihn die Bahn
var _cells := {}                         # Vector2i -> Array[int] (Übergänge mit einem Ende in der Zelle)
var _claims := {}                        # Kennung der Figur -> Hold
var _free_at := {}                       # Übergang -> Zeit (s), ab der wieder Autos angehalten werden
var _rail_cells := {}                    # Vector2i (2 m) -> true: hier ist ein Gleis nah
var _clock := 0.0


## Die freigehaltene Strecke einer Figur, solange sie hinübergeht.
class Hold extends Node:
	var info := {}
	var index := -1
	var until := 0.0                      # nur bei einer Bitte: so lange gilt sie
	func obstacle_info() -> Dictionary:
		return info


func setup(g: Node) -> void:
	game = g
	active = self
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/crossings.json"))
	if doc is Dictionary:
		for r: Array in doc["crossings"]:
			var i := list.size()
			list.append({"a": Vector3(r[0], 0.0, r[1]), "b": Vector3(r[2], 0.0, r[3]), "road": int(r[4]) == 1, "rail": int(r[5]) == 1})
			for e: String in ["a", "b"]:
				var p: Vector3 = list[i][e]
				var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
				if not _cells.has(key):
					_cells[key] = []
				_cells[key].append(i)
	var tram: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/tram.json"))
	if tram is Dictionary:
		for t: Dictionary in tram["tracks"]:
			var pts: Array = t["points"]
			for k in pts.size() - 1:
				var p := Vector2(pts[k][0], pts[k][2])
				var q := Vector2(pts[k + 1][0], pts[k + 1][2])
				var n := maxi(1, ceili(p.distance_to(q)))
				for m in n:
					var at := p.lerp(q, float(m) / n)
					for dx in range(-2, 3):
						for dz in range(-2, 3):
							_rail_cells[Vector2i(floori((at.x + dx * 1.5) * 0.5), floori((at.y + dz * 1.5) * 0.5))] = true


func _exit_tree() -> void:
	if active == self:
		active = null


## Aufräumen: Wer weggelaufen, umgefallen oder drüben ist, hält nichts mehr frei.
func _physics_process(delta: float) -> void:
	_clock += delta
	for id: int in _claims.keys():
		var ped := instance_from_id(id) as Pedestrian
		var h: Hold = _claims[id]
		# Eine Bitte gilt nur kurz: Kommt er trotzdem nicht los, lässt er die Autos wieder fahren (sonst warteten beide aufeinander)
		if h.info.has("wish") and _clock > h.until:
			_free_at[h.index] = _clock + ActorBalance.CROSS_REST
			h.queue_free()
			_claims.erase(id)
			continue
		if ped == null or not ped.holds_road():
			h.queue_free()
			_claims.erase(id)


## Ein Übergang in der Nähe von `pos`: {"i", "from", "to", "road", "rail"} oder leer. `last` (Nummer) kommt nicht gleich wieder dran.
## Er muss auf dem Gehweg erreichbar sein: Sonst liefe man bis an die letzte Ecke der eigenen Insel (am Gleis) und bliebe dort stehen.
func near(pos: Vector3, last: int, rng: RandomNumberGenerator) -> Dictionary:
	if WorldDepth.is_below(pos):
		return {}
	var found: Array = []
	var r := ActorBalance.CROSS_NEAR
	for cx in range(floori((pos.x - r) / CELL), floori((pos.x + r) / CELL) + 1):
		for cz in range(floori((pos.z - r) / CELL), floori((pos.z + r) / CELL) + 1):
			for i: int in _cells.get(Vector2i(cx, cz), []):
				if i == last:
					continue
				var da := _flat(pos, list[i]["a"])
				var db := _flat(pos, list[i]["b"])
				if minf(da, db) < r:
					found.append([i, da < db])
	var map := get_world_3d().navigation_map
	while not found.is_empty():
		var pick: Array = found.pop_at(rng.randi() % found.size())
		var c: Dictionary = list[pick[0]]
		var from: Vector3 = c["a"] if pick[1] else c["b"]
		var path := NavigationServer3D.map_get_path(map, pos, from, true, Pedestrian.NAV_WALK)
		if path.is_empty() or _flat(path[path.size() - 1], from) < 1.0:
			return {"i": pick[0], "from": from, "to": c["b"] if pick[1] else c["a"], "road": c["road"], "rail": c["rail"], "phase": "go", "t": 0.0}
	return {}


## Wer eine Weile am Rand gestanden hat, dem machen die Autos Platz (wer noch bequem halten kann). `ped` geht erst, wenn `may_go` es erlaubt.
func wish(ped: Pedestrian, from: Vector3, to: Vector3, index: int) -> void:
	if _claims.has(ped.get_instance_id()) or _clock < float(_free_at.get(index, 0.0)) or _flat(game.call("player_pos"), from) > ActorBalance.YIELD_RANGE - 4.0:
		return
	if _clock < float(_rail_shut.get(index, 0.0)):
		return                       # die Bahn kommt: Dafür muss kein Auto halten
	_free_at[index] = _clock + ActorBalance.CROSS_GIVE_UP      # je Übergang bittet nur einer
	_claim(ped, from, to, index)
	(_claims[ped.get_instance_id()] as Hold).info["wish"] = true
	(_claims[ped.get_instance_id()] as Hold).until = _clock + ActorBalance.WISH_TIME
	stats["wished"] += 1


static func _flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()


## Kann `ped` jetzt von `from` nach `to` gehen? Dann gehört ihm die Strecke, bis er drüben ist (`Pedestrian.holds_road`).
## `index`: Nummer des Übergangs, -1 = irgendwo über die Straße.
func may_go(ped: Pedestrian, from: Vector3, to: Vector3, speed: float, index := -1) -> bool:
	var need := _flat(from, to) / maxf(speed, 0.5) + 0.8
	var tram := _system("tram", "blocked_in")
	if tram != null:
		# Über die Gleise nur, wenn in der ganzen Zeit keine Bahn kommt: Sie hat Vorrang
		for k in 5:
			var p := from.lerp(to, float(k) / 4.0)
			if near_rail(p) and bool(tram.call("blocked_in", p, 1.2, need + 1.5)):
				stats["no_tram"] += 1
				_rail_shut[index] = _clock + 0.5
				var h: Hold = _claims.get(ped.get_instance_id())
				if h != null and h.info.has("wish"):
					h.until = 0.0
				return false
	var traffic := _system("traffic", "can_cross")
	if traffic != null:
		var me: Vector3 = game.call("player_pos")
		var may_stop := _flat(me, from) < ActorBalance.YIELD_RANGE - 4.0 and _flat(me, to) < ActorBalance.YIELD_RANGE - 4.0 \
				and (_clock >= float(_free_at.get(index, 0.0)) or _claims.has(ped.get_instance_id()) or _held(index))
		var got: int = traffic.call("can_cross", Vector2(from.x, from.z), Vector2(to.x, to.z), need, may_stop)
		if got == 0:
			stats["no_car"] += 1
			return false
		if got == 1:
			stats["yielded"] += 1
			_free_at[index] = _clock + need + ActorBalance.CROSS_REST
	_claim(ped, from, to, index)
	return true


## Halten die Autos an diesem Übergang schon für jemanden? Dann gehen die anderen gleich mit.
func _held(index: int) -> bool:
	if index >= 0:
		for h: Hold in _claims.values():
			if h.index == index:
				return true
	return false


func _claim(ped: Pedestrian, from: Vector3, to: Vector3, index: int) -> void:
	var id := ped.get_instance_id()
	var h: Hold = _claims.get(id)
	if h == null:
		h = Hold.new()
		h.add_to_group("road_obstacles")
		add_child(h)
		_claims[id] = h
	h.index = index
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	h.info = {"pos": (a + b) * 0.5, "dir": (b - a).normalized(), "hl": maxf(a.distance_to(b) * 0.5 - 0.6, 0.4), "hw": HALF_WIDTH, "kind": "ped"}


func claims() -> int:
	return _claims.size()


## Steht jemand hier so nah am Gleis, dass die Bahn für ihn hielte?
func in_clearance(p: Vector3) -> bool:
	if not near_rail(p):
		return false
	var tram := _system("tram", "in_clearance")
	return tram != null and bool(tram.call("in_clearance", p))


## Steht jemand hier im Weg einer Bahn, die gleich kommt?
func train_near(p: Vector3) -> bool:
	if not in_clearance(p):
		return false
	var tram := _system("tram", "blocked_in")
	return tram != null and bool(tram.call("blocked_in", p, 0.4, ActorBalance.RAIL_AHEAD + 1.0))


func near_rail(p: Vector3) -> bool:
	return _rail_cells.has(Vector2i(floori(p.x * 0.5), floori(p.z * 0.5)))


## Muss jemand mit Ziel, der in Richtung `dir` geht, jetzt vor dem Gleis warten? Wer schon darauf steht, geht weiter.
func rail_wait(pos: Vector3, dir: Vector3) -> bool:
	if WorldDepth.is_below(pos):
		return false                 # unter der Straße (Auftrag 62)
	var ahead := pos + dir * 1.3
	if not near_rail(ahead):
		return false
	var tram := _system("tram", "blocked_in")
	return tram != null and bool(tram.call("blocked_in", ahead, 0.5, ActorBalance.RAIL_AHEAD)) and not bool(tram.call("blocked_in", pos, 0.4, ActorBalance.RAIL_AHEAD))


func _system(id: String, method: String) -> Node:
	var systems: Variant = game.get("systems") if game != null else null
	var s: Variant = (systems as Dictionary).get(id) if systems is Dictionary else null
	return s if s is Node and (s as Node).has_method(method) else null
