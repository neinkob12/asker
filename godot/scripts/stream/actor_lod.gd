class_name ActorLod
extends Node
## Stufenleiter und Pool für Passanten (Auftrag 55, Strang `stream2`, Teil B). Zahlen und Erklärung: `ActorBalance`,
## godot/docs/leistung.md. Der Knoten hängt am `PedManager` (Eltern), liest die Gruppe `pedestrians` und sagt jeder Figur ihre Stufe:
##   0 nah     alles wie vorher
##   1 mittel  kein Blick, kein Schatten (`Pedestrian.set_detail`)
##   2 fern    Animation und Skelett eingefroren, keine Ausweichrechnung
##   3 Pool    (nur Passanten des Verwalters, die nichts tun) Figur freigegeben, Datensatz bleibt; näher als `POOL_IN` wird sie neu gebaut
## Wer handelt (kämpft, flieht, Hände hoch, schaut dem Spieler nach, wird getroffen, hat eine andere Rolle als „civil“), bleibt mindestens
## mittel und wird nie in den Pool gelegt. Dazu das Ragdoll-Budget (`RAGDOLL_MAX` gleichzeitig) und das Wegräumen ferner Liegender.
## Der Knoten kennt `Pedestrian` und `PedManager` nicht beim Namen (nur Eigenschaften und Methoden mit `call`): Prüfskripte, die ihn
## allein übersetzen, brauchen keine Autoloads.

## Zustände: aus der Enum des Passanten gelesen (siehe `_resolve_states`)
const ACTING := ["RAGDOLL", "GETUP", "KO", "DEAD", "STAGGER", "FIGHT", "FLEE", "THREAT", "AIM", "ORDER"]
const PASSIVE := ["WANDER", "PAUSE", "STAND", "SIT"]
const POOLABLE := ["WANDER", "PAUSE", "STAND"]

static var stats := {"tier0": 0, "tier1": 0, "tier2": 0, "pooled": 0, "live": 0, "pool_events": 0, "wake_events": 0,
		"ragdoll_cut": 0, "lying_removed": 0, "frozen": 0, "last_wake_ms": 0.0, "max_wake_ms": 0.0}

var enabled := true
var pooling := true
var viewpoint := Vector3.ZERO
var tiers := {}                          # Instanz-ID -> aktuelle Stufe (0 bis 2)

var _tick := 0.0
var _wake_cd := 0.0
var _have_view := false
var _last_view := Vector3.ZERO
var _states := {}                        # Name -> Zahlenwert des Zustands
var _acting: Array[int] = []
var _passive: Array[int] = []
var _poolable: Array[int] = []
var _wake_queue: Array = []              # Datensätze, die im nächsten Takt aufgebaut werden (nah zuerst)
var _burst := 0


func _init() -> void:
	add_to_group("stream_actor_lod")
	add_to_group("stream_actors")             # das Streaming-Schalter-Ereignis (`set_streaming`) erreicht auch diesen Knoten
	name = "Akteurstufen"
	process_priority = -89
	process_physics_priority = -91


func _ready() -> void:
	# Testmenü (godot/docs/testmenue.md); der Autoload wird erst zur Laufzeit gesucht (Prüfskripte ohne Autoloads)
	var ev := get_node_or_null("/root/Events")
	if ev != null and ev.has_method("on"):
		ev.call("on", "cheats_collect", _on_cheats_collect)


func _on_cheats_collect(d: Dictionary) -> void:
	d["add"].call("Leistung", "Akteurstufen und Pool an/aus (jetzt %s)" % ("an" if enabled else "aus"), func() -> String:
		set_enabled(not enabled)
		return "Akteurstufen %s: nah, mittel, fern, Pool" % ("an" if enabled else "aus"))
	d["add"].call("Leistung", "Akteure: Stand anzeigen", func() -> String:
		return status_text())
	d["add"].call("Leistung", "Akteure: alle Pool-Figuren aufwecken", func() -> String:
		var mgr := _manager()
		var n := int(mgr.call("pooled_count")) if mgr != null and mgr.has_method("pooled_count") else 0
		if mgr != null and mgr.has_method("wake_all"):
			mgr.call("wake_all")
		return "%d Figuren aufgebaut" % n)


## Ein Satz für F3 und das Testmenü.
func status_text() -> String:
	return "Figuren %d gebaut, %d im Pool · Stufen nah %d, mittel %d, fern %d · Pool-Läufe %d, Aufbauten %d (letzter %.1f ms)" % [
			int(stats["live"]), int(stats["pooled"]), int(stats["tier0"]), int(stats["tier1"]), int(stats["tier2"]),
			int(stats["pool_events"]), int(stats["wake_events"]), float(stats["last_wake_ms"])]


func _manager() -> Node:
	return get_parent()


## Die Zahlenwerte der Zustände liest der Knoten erst zur Laufzeit aus dem Skript des Passanten.
func _resolve_states(ped: Object) -> void:
	var scr := ped.get_script() as GDScript
	if scr == null:
		return
	var consts := scr.get_script_constant_map()
	var st = consts.get("State")
	if not (st is Dictionary):
		return
	_states = (st as Dictionary).duplicate()
	for n in ACTING:
		if _states.has(n):
			_acting.append(int(_states[n]))
	for n in PASSIVE:
		if _states.has(n):
			_passive.append(int(_states[n]))
	for n in POOLABLE:
		if _states.has(n):
			_poolable.append(int(_states[n]))


func _state_id(n: String) -> int:
	return int(_states.get(n, -99))


## Handelt die Figur gerade (bleibt mindestens mittel)?
func is_acting(ped: Object) -> bool:
	if _acting.is_empty():
		return false
	if String(ped.get("role")) != "civil":
		return true
	var s := int(ped.get("state"))
	if _acting.has(s):
		return true
	if bool(ped.get("watch_player")) or bool(ped.get("wounded")) or bool(ped.get("dead")):
		return true
	return false


## WICHTIG (Auftrag 56): Wer eine Figur über mehrere Bilder festhält, prüft vor JEDEM Zugriff `is_instance_valid` oder setzt die Marke
## `keep_live`. Ein Methodenaufruf auf eine freigegebene Figur ist im Spiel kein Skriptfehler, sondern ein Absturz (Signal 11); nur mit
## angehängtem Debugger (Start aus dem Editor) meldet Godot ihn. `tools/check_freed.gd` sucht solche Stellen.
## Darf die Figur nicht in den Pool? Telefonierende Zeugen (die Fahndung hält ihre Figur in einer Liste, eine freigegebene Instanz
## wäre dort ein Fehler) und alles, was ein anderes System mit der Marke `keep_live` ausdrücklich festhält. Einfrieren dürfen sie
## trotzdem (die Figur selbst bleibt ja).
func is_pinned(ped: Object) -> bool:
	return bool(ped.get("phone_mode")) or ped.has_meta("keep_live")


## Stufe zum Abstand `d`; `cur` ist die jetzige (Hysterese: die fernere Stufe gilt erst `HYSTERESIS` jenseits der Grenze, die nähere
## wieder diesseits).
static func tier_for(d: float, cur: int) -> int:
	var bounds := [ActorBalance.TIER_NEAR, ActorBalance.TIER_MID, ActorBalance.TIER_FAR]
	var t := 0
	for k in 3:
		var limit: float = float(bounds[k]) + (ActorBalance.HYSTERESIS if cur <= k else 0.0)
		if d > limit:
			t = k + 1
	return t


func _process(delta: float) -> void:
	_wake_cd -= delta
	if not enabled:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = ActorBalance.TICK
		_update_tiers()
	_pump_wakes()


func _physics_process(_delta: float) -> void:
	if not enabled or _acting.is_empty():
		return
	# Vor allem anderen: wer ferne und eingefroren ist und jetzt handelt, taut sofort auf (Treffer, Sturz, Stoß von außen)
	var ragdolls: Array = []
	for p in get_tree().get_nodes_in_group("pedestrians"):
		var ped := p as Node3D
		if ped == null or not ped.has_method("set_detail"):
			continue
		if int(ped.get("detail")) >= 2 and is_acting(ped):
			ped.call("set_detail", 1)
		if int(ped.get("state")) == _state_id("RAGDOLL"):
			ragdolls.append(ped)
	_cap_ragdolls(ragdolls)


# --- Stufen -------------------------------------------------------------------------------------------------------------------

func _world_view() -> Vector3:
	return StreamCells.find_world_view(self, viewpoint)


func _outside(p: Vector3) -> bool:
	return absf(p.x) > ActorBalance.VIEW_LIMIT or absf(p.z) > ActorBalance.VIEW_LIMIT


func _update_tiers() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var raw := cam.global_position if cam != null else viewpoint
	var fwd := -cam.global_transform.basis.z if cam != null else Vector3.ZERO
	viewpoint = _world_view()
	var jumped := _have_view and viewpoint.distance_to(_last_view) > StreamBalance.TELEPORT_DIST
	var first := not _have_view                      # der erste Takt nach dem Start oder Laden: der Spieler steht oft nicht mehr, wo gebaut wurde
	_last_view = viewpoint
	_have_view = true
	if jumped or first:
		_burst = ActorBalance.WAKE_BURST
	var counts := [0, 0, 0]
	var frozen := 0
	var pool_candidates: Array = []              # [Abstand, Figur]
	var peds := get_tree().get_nodes_in_group("pedestrians")
	for p in peds:
		var ped := p as Node3D
		if ped == null or not ped.has_method("set_detail"):
			continue
		if _acting.is_empty():
			_resolve_states(ped)
		var pos := ped.global_position
		var ref := raw if _outside(pos) else viewpoint
		var off := pos - ref
		off.y = 0.0
		var d := off.length()
		var d_real := d                                  # ohne den Zuschlag für „hinter der Kamera“ (der Pool braucht einen festen Abstand)
		if ActorBalance.BEHIND_BONUS > 0.0 and d > ActorBalance.BEHIND_MIN and fwd != Vector3.ZERO and off.dot(fwd) < 0.0:
			d += ActorBalance.BEHIND_BONUS
		var id := ped.get_instance_id()
		var cur := int(tiers.get(id, 0))
		var want := mini(tier_for(d, cur), 2)          # jenseits von TIER_FAR bleibt es „fern“ (der Pool ist keine Stufe der Figur)
		var acting := is_acting(ped)
		if acting:
			want = mini(want, 1)
		if want == 2 and not _is_passive(ped):
			want = 1
		if want != int(ped.get("detail")):
			ped.call("set_detail", want)
		tiers[id] = want
		counts[want] += 1
		if want == 2:
			frozen += 1
			ped.set("cam_dist", d)
		if pooling and ActorBalance.POOL_ENABLED and d_real > ActorBalance.POOL_OUT and not acting and not is_pinned(ped):
			pool_candidates.append([d_real, ped])
	stats["tier0"] = counts[0]
	stats["tier1"] = counts[1]
	stats["tier2"] = counts[2]
	stats["frozen"] = frozen
	_lying_cleanup(peds, raw)
	_pool_step(pool_candidates)
	_plan_wakes()
	# aufräumen: Figuren, die es nicht mehr gibt
	for id in tiers.keys():
		if not is_instance_id_valid(id):
			tiers.erase(id)


func _is_passive(ped: Object) -> bool:
	return _passive.has(int(ped.get("state")))


## Liegende (K. o., tot) weit weg: nach `LIE_FAR_REMOVE` Sekunden weg (der Passant kommt an anderer Stelle neu, siehe `_fade_and_respawn`).
func _lying_cleanup(peds: Array, raw: Vector3) -> void:
	var ko := _state_id("KO")
	var dead := _state_id("DEAD")
	for p in peds:
		var ped := p as Node3D
		if ped == null or not ped.has_method("set_detail"):
			continue
		var s := int(ped.get("state"))
		if s != ko and s != dead:
			continue
		var ref := raw if _outside(ped.global_position) else viewpoint
		var off := ped.global_position - ref
		off.y = 0.0
		if off.length() > ActorBalance.TIER_MID and float(ped.get("state_time")) > ActorBalance.LIE_FAR_REMOVE \
				and float(ped.get("state_time")) < 1.0e5:
			ped.set("state_time", 1.0e6)       # die Bedingung in `_physics_process` (KO/DEAD) räumt im nächsten Schritt auf
			stats["lying_removed"] += 1


## Ragdoll-Budget: höchstens `RAGDOLL_MAX` simulierte Passanten; wer weiter weg ist als `RAGDOLL_FAR_STOP` oder zu viel ist, legt sich hin
## (die Figur beendet ihre Simulation im nächsten eigenen Schritt, wie nach `RAGDOLL_MAX_TIME`).
func _cap_ragdolls(list: Array) -> void:
	if list.is_empty():
		return
	var limit_time := 3.0
	var scr = list[0].get_script() as GDScript
	if scr != null:
		limit_time = float(scr.get_script_constant_map().get("RAGDOLL_MAX_TIME", 3.0))
	var over := list.size() - ActorBalance.RAGDOLL_MAX
	if over > 0:
		list.sort_custom(func(a, b): return float(a.get("state_time")) > float(b.get("state_time")))     # die ältesten zuerst
	for i in list.size():
		var ped: Node3D = list[i]
		var cut := i < over
		if not cut:
			var off := ped.global_position - viewpoint
			off.y = 0.0
			cut = off.length() > ActorBalance.RAGDOLL_FAR_STOP and not _outside(ped.global_position)
		if cut and float(ped.get("state_time")) < limit_time + 0.05:
			ped.set("state_time", limit_time + 0.1)
			stats["ragdoll_cut"] += 1


# --- Pool -------------------------------------------------------------------------------------------------------------------

func _pool_step(candidates: Array) -> void:
	var mgr := _manager()
	if mgr == null or not mgr.has_method("pool_ped") or candidates.is_empty():
		return
	candidates.sort_custom(func(a, b): return float(a[0]) > float(b[0]))      # die fernste zuerst
	var n := 0
	for c in candidates:
		if n >= ActorBalance.POOL_PER_TICK:
			break
		var ped: Node3D = c[1]
		if not _poolable.has(int(ped.get("state"))):
			continue
		if int(mgr.call("live_count")) <= ActorBalance.MIN_LIVE:
			break
		if bool(mgr.call("pool_ped", ped)):
			n += 1
			stats["pool_events"] += 1
	stats["pooled"] = int(mgr.call("pooled_count"))
	stats["live"] = int(mgr.call("live_count"))


func _plan_wakes() -> void:
	var mgr := _manager()
	_wake_queue.clear()
	if mgr == null or not mgr.has_method("pooled_records"):
		return
	var recs: Array = mgr.call("pooled_records")
	var near: Array = []
	for r in recs:
		var off: Vector3 = (r["pos"] as Vector3) - viewpoint
		off.y = 0.0
		near.append([off.length(), r])
	near.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var live := int(mgr.call("live_count"))
	for e in near:
		if float(e[0]) < ActorBalance.POOL_IN or live + _wake_queue.size() < ActorBalance.MIN_LIVE:
			_wake_queue.append(e[1])
	stats["pooled"] = recs.size()
	stats["live"] = live


func _pump_wakes() -> void:
	if _wake_queue.is_empty():
		_burst = 0              # nichts zu holen: der Stoß nach einem Sprung verfällt (sonst käme er später auf einmal)
		return
	var n := 0
	var limit := 1 + (_burst if _burst > 0 else 0)
	if _burst > 0 and _wake_cd > 0.0:
		_wake_cd = 0.0          # nach einem Sprung ohne Pause: der Spieler soll nicht vor leeren Straßen stehen
	while not _wake_queue.is_empty() and _wake_cd <= 0.0 and n < limit:
		var rec: Dictionary = _wake_queue.pop_front()
		var mgr := _manager()
		if mgr == null:
			return
		var t0 := Time.get_ticks_usec()
		if bool(mgr.call("wake_record", rec)):
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0
			stats["wake_events"] += 1
			stats["last_wake_ms"] = ms
			stats["max_wake_ms"] = maxf(float(stats["max_wake_ms"]), ms)
			n += 1
			_wake_cd = ActorBalance.WAKE_INTERVAL
	if _wake_queue.is_empty():
		_burst = 0


## Prüfhilfe: alles sofort aufwecken und alle Stufen auf 0 (Teil B aus), oder wieder rechnen lassen.
func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		var mgr := _manager()
		if mgr != null and mgr.has_method("wake_all"):
			mgr.call("wake_all")
		for p in get_tree().get_nodes_in_group("pedestrians"):
			if p.has_method("set_detail"):
				p.call("set_detail", 0)
		tiers.clear()
	_tick = 0.0
