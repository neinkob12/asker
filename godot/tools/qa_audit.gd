extends RefCounted
## Gemeinsame Invarianten für `check_scenarios.gd` und `check_monkey.gd` (Auftrag 55, Strang „qa“).
## Ein Prüfer schaut sich die ganze Welt an und meldet, was nie sein darf: Zahlen, die keine sind (NaN, INF), Passanten unter dem
## Boden oder im Himmel, Figuren, die länger als 60 Spielsekunden im selben Zwischenzustand hängen, tote Verweise in den Listen der
## Systeme, Spieler zugleich im Auto und auf dem Rad. Jeder Fund steht einmal im Bericht (mit Schlüssel), `problems` ist die Liste.
##   var audit = load("res://tools/qa_audit.gd").new(tree, main)
##   audit.scan("Szenario X")        # prüft jetzt
##   audit.problems                  # alle Funde als Text

const STUCK_SECONDS := 60.0         # so lange darf eine Figur im selben Zwischenzustand bleiben (Spielsekunden)
const Y_MAX := 90.0                 # höher ist im Himmel
## Gruppen mit beweglichen Knoten, deren Lage endlich sein muss.
const MOVERS := ["pedestrians", "vehicles", "traffic_vehicles", "trams", "twowheelers", "fallen_bikes", "physprops", "officers",
		"customers", "clerks", "shoppers", "car_parts"]
## Gruppen, deren Mitglieder in Ruhe sauber sein müssen (kein Mitglied bleibt ohne Besitzer zurück).
const LIST_SYSTEMS := ["traffic", "tram", "shops", "crime", "carjack", "riders", "impact", "figures", "game"]

var tree: SceneTree
var main: Node
var GS: Node
var PedC
var problems: Array = []
var seen := {}
var clock := 0.0                    # Spielsekunden, vom Aufrufer mit `tick(delta)` vorgestellt
var state_since := {}               # Instanz-ID -> [Zustand, Beginn in Spielsekunden]
var scans := 0
## Zustände, in denen niemand länger als STUCK_SECONDS bleiben soll (Liegen nach K.O. und Tod ist erlaubt).
var transient_states: Array = []
## Bewegungsbefehle: Systeme geben sie immer wieder neu (Wache, Fahrgast weicht aus), darum zählt hier nur, ob die Figur dabei
## Weg zurücklegt (mindestens 2 × MOVE_MIN Meter innerhalb des Fensters, auch hin und her).
var moving_states: Array = []
const MOVE_MIN := 2.0
const NEAR_RANGE := 300.0          # weiter vom Spieler weg wird die Höhe nicht geprüft
## Felder von Systemen, die kein Fehler sind, wenn sie auf Freigegebenes zeigen: Beschriftungen des Testmenüs (die Seite ist zu) und
## der Zwischenspeicher „Passanten dieses Bildes“ der Wirkung; Einsätze der Fahndung halten ein Ziel, das inzwischen weg sein darf
## (die Einsatzlogik prüft es bei jedem Schritt). `saves._parked` hat feste Plätze: Ein geklautes oder weggeschobenes Auto (`anprall`) lässt
## seinen Platz leer, und genau daran erkennt der Spielstand, dass es fehlt.
const DEAD_OK := ["cheats.status_label", "cheats.state_label", "impact._peds", "impact.last_hit", "wanted.units", "wanted.incidents", "saves._parked"]


func _init(t: SceneTree, m: Node) -> void:
	tree = t
	main = m
	GS = t.root.get_node("GameState")
	PedC = load("res://scripts/pedestrian.gd")
	var S = PedC.State
	transient_states = [S.RAGDOLL, S.GETUP, S.STAGGER, S.FIGHT, S.THREAT, S.AIM, S.FLEE, S.ORDER]
	moving_states = [S.FLEE, S.ORDER]


func tick(delta: float) -> void:
	clock += delta


func report(key: String, text: String) -> void:
	if seen.has(key):
		return
	seen[key] = true
	problems.append(text)
	print("  PROBLEM ", text)


func finite3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _check_pos(label: String, what: String, p: Vector3, key: String, ground := true) -> void:
	if not finite3(p):
		report("nan:%s:%s" % [what, key], "%s: %s hat keine gültige Lage (%s)" % [label, what, str(p)])
		return
	# Weit vom Spieler gibt es keinen Boden (Teststrecken, entladene Kacheln): dort zählt nur, dass die Zahl endlich ist
	var near := true
	if main.player != null:
		var d: Vector3 = main.player_pos() - p
		near = Vector2(d.x, d.z).length() < NEAR_RANGE
	if not near:
		return
	if ground and p.y < WorldDepth.fall_limit(p):        # in der U-Bahn-Station liegt der Boden tiefer
		report("under:%s:%s" % [what, key], "%s: %s liegt unter dem Boden (y %.1f, x %.0f z %.0f)" % [label, what, p.y, p.x, p.z])
	elif p.y > Y_MAX:
		report("sky:%s:%s" % [what, key], "%s: %s ist im Himmel (y %.1f)" % [label, what, p.y])


## Prüft alles. `label` steht im Bericht (Szenario oder Schritt).
func scan(label: String) -> void:
	scans += 1
	var pl: Node3D = main.player
	if pl != null:
		_check_pos(label, "Spieler", pl.global_position, "player")
		if not finite3(pl.velocity):
			report("nan:player_vel", "%s: Spieler hat keine gültige Geschwindigkeit" % label)
	for g in MOVERS:
		for n in tree.get_nodes_in_group(g):
			var n3 := n as Node3D
			if n3 == null or n3.is_queued_for_deletion() or not n3.is_inside_tree():
				continue
			var ground: bool = g != "physprops"      # Gegenstände dürfen weit fallen, aber nie NaN werden
			_check_pos(label, "%s %s" % [g, n.name], n3.global_position, "%s:%s" % [g, n.get_instance_id()], ground)
			if n is RigidBody3D:
				var rb := n as RigidBody3D
				if not finite3(rb.linear_velocity) or not finite3(rb.angular_velocity):
					report("nanvel:%s" % n.get_instance_id(), "%s: %s hat keine gültige Geschwindigkeit" % [label, n.name])
	# Passanten: Knochen der Ragdoll und hängende Zustände
	for n in tree.get_nodes_in_group("pedestrians"):
		var ped = n
		if ped == null or not ped.has_method("start_ragdoll") or ped.is_queued_for_deletion() or not ped.is_inside_tree():
			continue
		if ped.ragdoll != null and ped.state == PedC.State.RAGDOLL:
			for b in ped.ragdoll.get_children():
				var b3 := b as Node3D
				if b3 != null:
					_check_pos(label, "Knochen von %s" % ped.name, b3.global_position, "bone:%s" % ped.get_instance_id())
					break
		_watch_state(label, ped)
	# Spielstand-Werte
	for pair in [["Gesundheit", GS.health], ["Schwarzgeld", GS.dirty], ["sauberes Geld", GS.clean], ["Aufmerksamkeit", GS.attention]]:
		var v := float(pair[1])
		if not is_finite(v):
			report("gs:%s" % pair[0], "%s: %s ist keine Zahl" % [label, pair[0]])
	if GS.health < 0.0 or GS.health > Balance.HEALTH_MAX + 0.01:
		report("gs:health_range", "%s: Gesundheit außerhalb (%.1f)" % [label, GS.health])
	if GS.attention < 0.0 or GS.attention > 100.0:
		report("gs:att_range", "%s: Aufmerksamkeit außerhalb (%.1f)" % [label, GS.attention])
	if GS.dirty < 0.0 or GS.clean < 0.0:
		report("gs:money_neg", "%s: negatives Geld (%.0f / %.0f)" % [label, GS.dirty, GS.clean])
	# Spieler nie zugleich im Auto und auf dem Rad
	if main.current_vehicle != null and main.riding != null and main.riding.mounted != null:
		report("both:%s" % label, "%s: Spieler sitzt zugleich im Auto und auf dem Rad" % label)
	if main.current_vehicle != null and not is_instance_valid(main.current_vehicle):
		report("vehicle_freed", "%s: current_vehicle zeigt auf ein gelöschtes Auto" % label)
	if main.current_vehicle == null and main.player != null and not main.player.active and not GS.down and not main.busy_scene \
			and main.riding != null and main.riding.mounted == null:
		var sh: Node = main.systems.get("shops")
		var hit: Node = main.systems.get("impact")
		var falls: bool = hit != null and hit.you != null and hit.you.active() and hit.you.time < 20.0          # Auftrag 66: umgefahren, liegt und steht wieder auf
		if (sh == null or sh.current_shop() == null) and not falls:
			report("player_inactive:%s" % label, "%s: Spieler ist ausgeschaltet, obwohl er weder im Auto noch auf dem Rad sitzt" % label)


## Merkt sich, seit wann eine Figur im selben Zustand ist; meldet Zwischenzustände über STUCK_SECONDS. Bei Bewegungsbefehlen
## (ORDER, FLEE) beginnt das Fenster neu, sobald die Figur sich um MOVE_MIN Meter bewegt hat.
func _watch_state(label: String, ped) -> void:
	var id: int = ped.get_instance_id()
	var st: int = int(ped.state)
	var pos: Vector3 = ped.global_position
	var rec: Array = state_since.get(id, [-1, clock, pos, 0.0])
	if int(rec[0]) != st:
		state_since[id] = [st, clock, pos, 0.0]
		return
	# Bewegungsbefehle: zurückgelegter Weg zählt (wer hin und her weicht, bewegt sich; wer gegen eine Wand läuft, nicht)
	var travelled: float = float(rec[3]) + Vector2(pos.x - rec[2].x, pos.z - rec[2].z).length()
	rec[2] = pos
	rec[3] = travelled
	if moving_states.has(st) and travelled >= MOVE_MIN * 2.0:
		state_since[id] = [st, clock, pos, 0.0]
		return
	state_since[id] = rec
	if ped.dead or st == PedC.State.DEAD:
		return
	if transient_states.has(st) and clock - float(rec[1]) > STUCK_SECONDS:
		if ped.has_meta("qa_ignore"):
			return
		report("stuck:%s:%d" % [id, st], "%s: %s hängt seit %.0f s im Zustand %d (Ort %s)" % [label, ped.name, clock - float(rec[1]), st, str(ped.global_position.snapped(Vector3(0.1, 0.1, 0.1)))])


## Wie oft ein Zustand schon besteht (Spielsekunden), ohne zu melden; für Berichte.
func oldest_transient() -> float:
	var worst := 0.0
	for id in state_since.keys():
		if not is_instance_id_valid(int(id)):
			continue                              # die Figur gibt es nicht mehr
		var rec: Array = state_since[id]
		var ped = instance_from_id(int(id))
		if ped == null or not ped.is_inside_tree() or bool(ped.get("dead")):
			continue
		if ped.process_mode == Node.PROCESS_MODE_DISABLED:
			continue                              # steht im Vorrat (`FigureReserve`), nicht in der Welt
		if transient_states.has(int(rec[0])):
			var age := clock - float(rec[1])
			if age > STUCK_SECONDS:
				print("     hängt: %s, Zustand %s seit %.0f s, Ort %s, Rolle %s, gerechnet %s, Marken %s" % [ped.name, rec[0], age, ped.global_position, ped.get("role"), ped.is_physics_processing(), ped.get_meta_list()])
			worst = maxf(worst, age)
	return worst


## Vergisst Figuren, die es nicht mehr gibt (hält die Liste klein).
func prune() -> void:
	var dead_ids := []
	for id in state_since.keys():
		if not is_instance_id_valid(int(id)):
			dead_ids.append(id)
	for id in dead_ids:
		state_since.erase(id)


func is_instance_id_valid(id: int) -> bool:
	return is_instance_valid(instance_from_id(id))


## Sucht in den Feldern der Systeme nach gelöschten Objekten (tote Einträge in Listen und Wörterbüchern). Gibt die Funde zurück.
func dead_references() -> Array:
	var out: Array = []
	for key in main.systems:
		var sys: Node = main.systems[key]
		if sys == null or not is_instance_valid(sys):
			continue
		for prop in sys.get_property_list():
			if (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
				continue
			var name := String(prop["name"])
			if DEAD_OK.has("%s.%s" % [key, name]):
				continue
			var val: Variant = sys.get(name)
			var n := _count_dead(val, 0)
			if n > 0:
				out.append("%s.%s: %d tote Einträge" % [key, name, n])
	return out


func _count_dead(val: Variant, depth: int) -> int:
	var t := typeof(val)
	if t == TYPE_OBJECT:
		return 0 if is_instance_valid(val) else 1
	if depth > 2:
		return 0
	var n := 0
	if t == TYPE_ARRAY:
		for e in (val as Array):
			if typeof(e) == TYPE_OBJECT:
				if not is_instance_valid(e):
					n += 1
			elif typeof(e) == TYPE_DICTIONARY or typeof(e) == TYPE_ARRAY:
				n += _count_dead(e, depth + 1)
	elif t == TYPE_DICTIONARY:
		var d: Dictionary = val
		for k in d:
			if typeof(k) == TYPE_OBJECT and not is_instance_valid(k):
				n += 1
			var e: Variant = d[k]
			if typeof(e) == TYPE_OBJECT:
				if not is_instance_valid(e):
					n += 1
			elif typeof(e) == TYPE_DICTIONARY or typeof(e) == TYPE_ARRAY:
				n += _count_dead(e, depth + 1)
	return n


func node_count() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


## Anzahl der Mitglieder je Gruppe (für Berichte über „aufgeräumt“).
func group_sizes(groups: Array) -> Dictionary:
	var out := {}
	for g in groups:
		out[g] = tree.get_nodes_in_group(g).size()
	return out
