extends Node
## Gerüst (Auftrag 54, Kurzname `game`): Missionen als Daten, Ziel-Anzeige, Marker in der Welt, Minikarte, große Karte (M),
## Missions-Übersicht (L), Kontakte mit Beziehung, Zähler. Beschreibung für Missions-Autoren: godot/docs/missionen.md.
##
## Öffentliche Methoden (für Prüfskripte und andere Teile):
##   start_mission(id) -> bool, abort_mission(), active_mission() -> Dictionary, is_done(id) -> bool, offers() -> Array,
##   stat(name) -> int, relation(id) -> int, add_relation(id, wert), add_mission(def) -> Array (Fehler), add_place(...)
## Ereignisse: mission_started {id}, mission_step {id, step}, mission_finished {id, success, reason}, contact_talked {contact}.

const SECTION := "game"
## Ereignisse, die mitgezählt werden: Ereignis -> Zähler
const COUNTED := {
	"sale_made": "sales",
	"vehicle_entered": "vehicles_entered",
	"vehicle_exited": "vehicles_exited",
	"punch_hit": "punches",
	"crime": "crimes",
	"weapon_fired": "shots",
	"shop_entered": "shops_entered",
	"robbery_started": "robberies_started",
}
const REASONS := {
	"died": "Du bist zusammengebrochen.",
	"arrested": "Du wurdest festgenommen.",
	"time": "Die Zeit ist abgelaufen.",
	"abort": "Abgebrochen.",
}

var game: Node
var contacts: Contacts
var markers: Markers
var runner: MissionRunner
var objective: ObjectivePanel
var minimap: Minimap
var nav: Navigator                      # Weg entlang der Straßen zum Wegpunkt oder Ziel (Auftrag 56)
var banner: MissionBanner
var layer: CanvasLayer
var demo_enabled := true
var last_error := ""
var defs: Dictionary = {}              # id -> Mission
var done: Dictionary = {}              # id -> wie oft geschafft
var failed: Dictionary = {}            # id -> wie oft gescheitert
var stats: Dictionary = {}             # Zähler (sales, vehicles_entered, cars_stolen, ...)
var _places: Dictionary = {}           # id -> {name, x, z, pos}
var _pos_cache: Dictionary = {}        # "x,z" -> Vector3 (für `pos` in Schritten)
var _listening: Dictionary = {}
var _parcel: Node3D
var _contact_marks: Dictionary = {}    # id -> Schlüssel des gesetzten Markers
var _slow := 0.0
var _waiting: Dictionary = {}          # Auftrag 56: geladene Mission {id, step}, die noch niemand angemeldet hat


func setup(g: Node) -> void:
	game = g
	process_mode = Node.PROCESS_MODE_ALWAYS          # Tasten M und L müssen auch im Fenster ankommen (das Spiel steht dann)
	demo_enabled = GameBalance.DEMO_ENABLED and not game.args.has("nodemo")
	var builtin := MissionDefs.all()
	for id in builtin:
		var d: Dictionary = builtin[id]
		if bool(d.get("demo", false)) and not demo_enabled:
			continue
		defs[id] = d
	for id in MissionDefs.PLACES:
		var p: Dictionary = MissionDefs.PLACES[id]
		add_place(String(id), String(p["name"]), float(p["x"]), float(p["z"]))
	layer = CanvasLayer.new()
	layer.name = "GameLayer"
	layer.layer = 9
	layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(layer)
	contacts = Contacts.new()
	contacts.name = "Kontakte"
	contacts.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(contacts)
	contacts.setup(self, demo_enabled)
	markers = Markers.new()
	markers.name = "Marker"
	markers.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(markers)
	markers.setup(self, layer)
	runner = MissionRunner.new()
	runner.sys = self
	_build_ui()
	Controls.add_key("map", KEY_M, "M   Karte")
	Controls.add_key("missions", KEY_L, "L   Missionen")               # Auftrag 56: Tab gehört dem Auswahlrad
	for ev in COUNTED:
		Events.on(ev, _on_counted.bind(ev))
	Events.on("robbery_finished", _on_counted.bind("robbery_finished"))
	GameState.died.connect(_on_died)
	GameState.arrested.connect(_on_arrested)
	GameState.register_section(SECTION, _save, _load, _reset)
	contacts.spawn_all()
	if game.kiosk != null:
		Events.send("marker_add", {"id": "shop:kiosk", "node": game.kiosk, "label": "Büdchen", "kind": "shop"})
	_refresh_contact_markers()
	Events.on("game_ready", _on_game_ready)


func _build_ui() -> void:
	var hud: Hud = game.hud
	# Auftrag 56 (hud): Ziel unten in der Mitte, Karte unten links, Ergebnis auf dem Band der Anzeige
	objective = ObjectivePanel.new()
	objective.name = "Ziel"
	objective.hud = hud
	hud.slot_bottom_center.add_child(objective)
	nav = Navigator.new()
	nav.setup(self, markers)
	minimap = Minimap.new()
	minimap.name = "Minikarte"
	minimap.sys = self
	minimap.markers = markers
	minimap.nav = nav
	hud.slot_minimap.add_child(minimap)
	banner = MissionBanner.new(hud.banner)


## Wörter, die im Ziel farbig stehen: Orte und Personen golden, Polizei blau, Ware grün.
func goal_words() -> Dictionary:
	var out := {"Büdchen": UiStyle.MISSION, "Polizei": UiStyle.LAW, "Streife": UiStyle.LAW, "Paket": UiStyle.GOODS, "Ware": UiStyle.GOODS, "Kunden": UiStyle.CLEAN, "Kunde": UiStyle.CLEAN}
	for id in _places:
		var n := String(_places[id]["name"])
		for article in ["dem ", "der ", "den "]:
			n = n.trim_prefix(article)
		out[n] = UiStyle.MISSION
	for id in contacts.ids():
		out[contacts.display_name(String(id))] = UiStyle.MISSION
	return out


# --- Lesen für Schritte und andere Teile ---

## Wo der Spieler auf der Karte steht. In einem Laden ist das die Ladentür draußen: Der Innenraum liegt weit abseits der
## Karte, Minikarte, Marker und Schritte der Missionen rechnen sonst mit Kilometern.
func player_pos() -> Vector3:
	var shops: Variant = game.systems.get("shops")
	if shops != null and shops.has_method("current_shop"):
		var cur: Variant = shops.call("current_shop")
		if cur != null and is_instance_valid(cur):
			var door: Variant = cur.get("door_pos")
			if door is Vector3:
				return door
	return game.player_pos()


func player_mode() -> String:
	return game.player_mode()


## Blickrichtung als Yaw (0 = nach Norden, -z), aus der Kamera.
func player_yaw() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var f := -cam.global_transform.basis.z
		return atan2(-f.x, -f.z)
	return game.player.rotation.y


## Aufmerksamkeit der Polizei (0 bis 100).
func attention() -> float:
	return GameState.attention


func stat(key: String) -> int:
	return int(stats.get(key, 0))


func relation(id: String) -> int:
	return contacts.relation(id)


func add_relation(id: String, amount: int) -> int:
	var v := contacts.add_relation(id, amount)
	_refresh_contact_markers()
	return v


func is_done(id: String) -> bool:
	return int(done.get(id, 0)) > 0


## Die Mission, die gerade läuft: {id, title, step, steps, text, counter}; leer, wenn keine läuft.
func active_mission() -> Dictionary:
	if not runner.is_active():
		return {}
	var step := runner.current_step()
	var type := runner.current_type()
	return {
		"id": runner.active_id, "title": String(runner.def["title"]), "giver": String(runner.def.get("giver", "")),
		"step": runner.step_index, "steps": (runner.def["steps"] as Array).size(),
		"text": type.text(self, step, runner.st), "counter": type.counter(self, step, runner.st),
		"type": String(step["type"]),
	}


## Alle Missionen, die jetzt angenommen werden könnten (mit Auftraggeber, Voraussetzungen erfüllt).
func offers() -> Array:
	var out: Array = []
	if runner == null or runner.is_active():
		return out
	for id in defs:
		var d: Dictionary = defs[id]
		if String(d.get("giver", "")) != "" and contacts.figure(String(d["giver"])) != null and can_start(d):
			out.append(d)
	return out


func offers_of(giver: String) -> Array:
	var out: Array = []
	for d in offers():
		if String((d as Dictionary).get("giver", "")) == giver:
			out.append(d)
	return out


## Sind die Voraussetzungen erfüllt (nicht schon erledigt, `requires`)?
func can_start(d: Dictionary) -> bool:
	var id := String(d["id"])
	if int(done.get(id, 0)) > 0 and not bool(d.get("repeatable", false)):
		return false
	var req: Dictionary = d.get("requires", {})
	for m in req.get("missions", []):
		if not is_done(String(m)):
			return false
	var rel: Dictionary = req.get("relation", {})
	for c in rel:
		if contacts.relation(String(c)) < int(rel[c]):
			return false
	var hours: Variant = req.get("hours", null)
	if hours is Array and (hours as Array).size() == 2:
		var from_h := float(hours[0])
		var to_h := float(hours[1])
		var h := GameState.hour
		var inside := (h >= from_h and h < to_h) if from_h <= to_h else (h >= from_h or h < to_h)
		if not inside:
			return false
	return true


# --- Orte ---

## Meldet einen benannten Ort an (Name im Dativ: "dem Hinterhof", damit "Geh zu <Name>" stimmt).
func add_place(id: String, display: String, x: float, z: float) -> void:
	_places[id] = {"name": display, "x": x, "z": z, "pos": ground(snap(Vector3(x, 0.0, z)))}


func place_pos(id: String) -> Variant:
	if _places.has(id):
		return _places[id]["pos"] as Vector3
	return null


## Der Ort eines Schritts: `at` (benannter Ort) oder `pos` ([x, z]); sonst null.
func resolve(step: Dictionary) -> Variant:
	if step.has("at"):
		return place_pos(String(step["at"]))
	if step.has("pos"):
		var a: Array = step["pos"]
		var key := "%s,%s" % [a[0], a[1]]
		if not _pos_cache.has(key):
			_pos_cache[key] = ground(snap(Vector3(float(a[0]), 0.0, float(a[1]))))
		return _pos_cache[key]
	return null


func place_name(step: Dictionary) -> String:
	if step.has("at") and _places.has(String(step["at"])):
		return String(_places[String(step["at"])]["name"])
	return "dem Ort"


## Nächster begehbarer Punkt (Navigationsfläche der Passanten).
func snap(p: Vector3) -> Vector3:
	var map: RID = game.peds.region.get_world_3d().navigation_map
	return NavPoints.closest(map, p)


## Bodenhöhe unter dem Punkt.
func ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p + Vector3(0, -3, 0), 1)
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		p.y = (hit["position"] as Vector3).y
	return p


# --- Missionen ---

## Meldet eine weitere Mission an (Daten wie in `MissionDefs.MISSIONS`). Gibt die Fehler zurück (leer = angemeldet).
func add_mission(d: Dictionary) -> Array:
	var errors := MissionDefs.validate(d, self)
	if errors.is_empty():
		defs[String(d["id"])] = d
		if _waiting.get("id", "") == String(d["id"]) and not runner.is_active():        # Auftrag 56: aus dem Spielstand, war noch nicht angemeldet
			var step := clampi(int(_waiting["step"]), 0, (d["steps"] as Array).size() - 1)
			_waiting = {}
			runner.start(defs[String(d["id"])], step, true)
	return errors


func start_mission(id: String) -> bool:
	last_error = ""
	if not defs.has(id):
		return _refuse("Unbekannte Mission '%s'." % id)
	if runner.is_active():
		return _refuse("Es läuft schon eine Mission.")
	var d: Dictionary = defs[id]
	var errors := MissionDefs.validate(d, self)
	if not errors.is_empty():
		return _refuse("Mission '%s' ist fehlerhaft: %s" % [id, "; ".join(errors)])
	if not can_start(d):
		return _refuse("Mission '%s' ist jetzt nicht verfügbar." % id)
	_waiting = {}
	runner.start(d)
	return true


func _refuse(msg: String) -> bool:
	last_error = msg
	print("[Missionen] ", msg)
	if game != null and game.hud != null:
		game.hud.toast(msg, "warn")
	return false


func abort_mission() -> void:
	runner.fail("abort")


func _on_died() -> void:
	_fail_if("died")


func _on_arrested(_grams: int, _money: float) -> void:
	_count("arrests")
	_fail_if("arrested")


func _fail_if(reason: String) -> void:
	if runner.is_active() and (runner.def.get("fail_on", ["died", "arrested"]) as Array).has(reason):
		runner.fail(reason)


## Hört auf ein Ereignis aus `Events` für die Schritte (einmal je Name).
func listen(event_name: String) -> void:
	if _listening.has(event_name):
		return
	_listening[event_name] = true
	Events.on(event_name, _on_step_event.bind(event_name))


func _on_step_event(data: Dictionary, event_name: String) -> void:
	runner.step_event(event_name, data)


# Rückmeldungen des Ablaufs (MissionRunner)

func on_mission_started(id: String, resumed: bool) -> void:
	objective.words = goal_words()
	objective.show_mission(String(defs[id]["title"]), bool(defs[id].get("demo", false)))
	if not resumed:
		banner.show_start(String(defs[id]["title"]))
	_refresh_contact_markers()
	if not resumed:
		Events.send("mission_started", {"id": id})


func on_step_started(index: int) -> void:
	Events.send("mission_step", {"id": runner.active_id, "step": index})


func on_step_done(text: String) -> void:
	objective.show_done(text)
	Sfx.play("click", -6.0)


func on_goal_changed(text: String, counter: String, flash: bool) -> void:
	objective.set_goal(text, counter, flash)


func on_counter_changed(counter: String) -> void:
	objective.set_counter(counter)


func on_mission_cleared() -> void:
	objective.clear()
	remove_parcel()
	_refresh_contact_markers()


func on_mission_finished(id: String, d: Dictionary, success: bool, reason: String) -> void:
	objective.clear()
	remove_parcel()
	var detail := ""
	if success:
		done[id] = int(done.get(id, 0)) + 1
		_count("missions_done")
		var r: Dictionary = d.get("reward", {})
		if float(r.get("dirty", 0.0)) > 0.0:
			GameState.add_dirty(float(r["dirty"]))
		if float(r.get("clean", 0.0)) > 0.0:
			GameState.clean += float(r["clean"])
			GameState.changed.emit()
		var rel: Dictionary = r.get("relation", {})
		for c in rel:
			contacts.add_relation(String(c), int(rel[c]))
		detail = MissionLog.reward_text(self, d).trim_prefix("Lohn: ")
		Sfx.play("click", -3.0)
	else:
		failed[id] = int(failed.get(id, 0)) + 1
		_count("missions_failed")
		var pen: Dictionary = (d.get("penalty", {}) as Dictionary).get("relation", {})
		for c in pen:
			contacts.add_relation(String(c), int(pen[c]))
		detail = String(REASONS.get(reason, reason))
	if reason != "abort":
		banner.show_result(success, String(d.get("title", id)), detail)
	_refresh_contact_markers()
	Events.send("mission_finished", {"id": id, "success": success, "reason": reason})


# --- Gespräche ---

## E auf einen Kontakt (aus `Contacts.Handler`).
func on_contact_interact(id: String) -> void:
	var m: Menus = game.menus
	if m.is_open() or game.busy_scene:
		return
	if runner.is_active():
		var step := runner.current_step()
		if String(step["type"]) == "talk" and String(step["target"]) == id:
			var line := String(step.get("line", contacts.text_of(id)))
			if m.open_custom("talk", MissionLog.build_talk(self, id, line), 440.0):
				m.closed.connect(func(_k: String) -> void: Events.send("contact_talked", {"contact": id}), CONNECT_ONE_SHOT)
			return
		m.open_custom("talk", MissionLog.build_talk(self, id, "%s Du hast gerade etwas zu erledigen." % contacts.text_of(id)), 440.0)
		return
	var list := offers_of(id)
	if not list.is_empty():
		m.open_custom("offer", MissionLog.build_offer(self, list[0]), 530.0)
		return
	m.open_custom("talk", MissionLog.build_talk(self, id, contacts.text_of(id)), 440.0)


# --- Paket (Ziel `deliver`) ---

class Parcel extends StaticBody3D:
	var label := "Paket"
	var on_take: Callable

	func interact_hint(_player: Node) -> String:
		return "E  %s aufnehmen" % label

	func interact(_player: Node) -> void:
		if on_take.is_valid():
			on_take.call()


func spawn_parcel(label: String, pos: Vector3, on_take: Callable) -> void:
	remove_parcel()
	var p := Parcel.new()
	p.name = "Paket"
	p.label = label
	p.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.5, 0.55)
	cs.shape = box
	cs.position.y = 0.25
	p.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 0.42, 0.45)
	mi.mesh = bm
	mi.position.y = 0.21
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.47, 0.3)
	mat.roughness = 0.9
	mi.material_override = mat
	p.add_child(mi)
	p.on_take = func() -> void:
		game.hud.toast("%s aufgenommen" % label, "info")
		Sfx.play("click", -3.0)
		on_take.call()
	game.add_child(p)
	p.global_position = pos
	_parcel = p


func remove_parcel() -> void:
	if _parcel != null and is_instance_valid(_parcel):
		_parcel.queue_free()
	_parcel = null


# --- Zähler ---

func _count(key: String, n := 1) -> void:
	stats[key] = int(stats.get(key, 0)) + n


func _on_counted(data: Dictionary, event_name: String) -> void:
	match event_name:
		"sale_made":
			_count("sales")
			_count("sale_grams", int(data.get("grams", 0)))
			_count("sale_total", int(roundf(float(data.get("total", 0.0)))))
		"vehicle_entered":
			_count("vehicles_entered")
			var src := String(data.get("source", ""))
			if src == "parked" or src == "traffic":
				_count("cars_stolen")
		"robbery_finished":
			_count("robberies" if bool(data.get("success", false)) else "robberies_failed")
		_:
			_count(String(COUNTED[event_name]))


# --- Anzeige ---

func _process(delta: float) -> void:
	if game == null or not game.game_ready or get_tree().paused:
		return
	runner.tick(delta)
	nav.tick(delta)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 1.0
		_refresh_contact_markers()
		var here := player_pos()
		game.hud.set_place(nav.net.street_at(Vector2(here.x, here.z)))       # Auftrag 56: Straßenname an der Karte


## Setzt die Marker der Kontakte: wer einen Auftrag hat, bekommt Zeichen und Ring, alle anderen einen blauen Punkt.
func _refresh_contact_markers() -> void:
	if contacts == null:
		return
	var offering := {}
	for d in offers():
		offering[String((d as Dictionary).get("giver", ""))] = true
	for id in contacts.ids():
		var fig := contacts.figure(String(id))
		if fig == null:
			continue
		var kind := "mission" if offering.has(id) else "info"
		var key := "%s:%d" % [kind, fig.get_instance_id()]
		if _contact_marks.get(id, "") == key:
			continue
		_contact_marks[id] = key
		Events.send("marker_add", {"id": "contact:%s" % id, "node": fig, "kind": kind,
				"label": contacts.display_name(String(id)) if kind == "info" else "%s: Auftrag" % contacts.display_name(String(id))})


# --- Karte und Übersicht (M, L) ---

func _input(event: InputEvent) -> void:
	if game == null or not game.game_ready:
		return
	if event.is_action_pressed("map"):
		toggle_window("map")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("missions"):
		if game.hud.slot_switches.visible:                       # Auftrag 56 (hud): im geklauten Einsatzwagen gehört L dem Blaulicht
			return
		toggle_window("missions")
		get_viewport().set_input_as_handled()


## Öffnet das Fenster `kind` ("map" oder "missions"), oder schließt es, wenn es schon offen ist.
func toggle_window(kind: String) -> void:
	var m: Menus = game.menus
	if m.kind == kind:
		m.close()
		return
	if m.is_open() or game.busy_scene or GameState.down:
		return
	if kind == "map":
		var content := BigMap.build(self, markers)
		m.open_custom("map", content, 420.0)
	else:
		m.open_custom("missions", MissionLog.build_log(self), 540.0, "left")


# --- Spielstand ---

func _save() -> Dictionary:
	return {
		"mission": runner.active_id if _waiting.is_empty() else String(_waiting["id"]), "step": runner.step_index if _waiting.is_empty() else int(_waiting["step"]),
		"done": done.duplicate(), "failed": failed.duplicate(), "stats": stats.duplicate(),
		"contacts": contacts.save(),
	}


func _load(d: Dictionary) -> void:
	runner.finish(false, "load", true)
	_waiting = {}
	done = _ints(d.get("done", {}))
	failed = _ints(d.get("failed", {}))
	stats = _ints(d.get("stats", {}))
	contacts.load_state(d.get("contacts", {}))
	var id := String(d.get("mission", ""))
	if id != "" and defs.has(id) and MissionDefs.validate(defs[id], self).is_empty():
		var steps := (defs[id]["steps"] as Array).size()
		runner.start(defs[id], clampi(int(d.get("step", 0)), 0, steps - 1), true)
	elif id != "":
		_waiting = {"id": id, "step": int(d.get("step", 0))}     # Auftrag 56: „Erster Tag“ meldet sich erst mit `game_ready` an
	_refresh_contact_markers()


func _reset() -> void:
	_waiting = {}
	if runner != null:
		runner.finish(false, "reset", true)
	done = {}
	failed = {}
	stats = {}
	if contacts != null:
		contacts.reset()
		_refresh_contact_markers()


func _ints(src: Dictionary) -> Dictionary:
	var out := {}
	for k in src:
		out[String(k)] = int(src[k])
	return out


# --- Entwicklungshilfe für Bilder ---

## `-- --mission=demo_paket`, `--offer=demo_paket`, `--bigmap`, `--missions`, `--near=<kontakt|ort>` (Spieler dorthin stellen).
func _on_game_ready(_d: Dictionary) -> void:
	var a: Dictionary = game.args
	if a.has("near"):
		var key := String(a["near"])
		var p: Variant = null
		if contacts.figure(key) != null:
			p = contacts.figure(key).global_position + Vector3(0, 0.3, 3.0)
		elif place_pos(key) != null:
			p = (place_pos(key) as Vector3) + Vector3(0, 0.3, 3.0)
		if p != null:
			game.player.global_position = p
			game.player.rotation.y = 0.0
	if a.has("mission"):
		start_mission(String(a["mission"]))
	await get_tree().create_timer(0.4).timeout
	if a.has("offer") and defs.has(String(a["offer"])):
		game.menus.open_custom("offer", MissionLog.build_offer(self, defs[String(a["offer"])]), 530.0)
	if a.has("bigmap"):
		toggle_window("map")
	if a.has("missions"):
		toggle_window("missions")


func _exit_tree() -> void:
	if nav != null:
		nav.detach()
