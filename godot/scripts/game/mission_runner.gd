class_name MissionRunner
extends RefCounted
## Der Ablauf einer Mission (Auftrag 54, Gerüst): geht die Schritte nacheinander durch, fragt die Art des Schritts (`StepType`)
## nach Erledigung, Satz, Zähler und Marker, verwaltet die Zeitgrenze, Erfolg und Scheitern. Hält immer höchstens eine Mission.

var sys: Node
var active_id := ""
var def: Dictionary = {}
var step_index := 0
var st: Dictionary = {}                 # Laufzeit-Zustand des aktuellen Schritts
var step_time := 0.0                    # Sekunden seit Beginn des Schritts (für die allgemeine Zeitgrenze `time`)
var mission_time := 0.0
var _marker_key := ""
var _last_text := ""
var _last_counter := ""
var _finishing := false

const MARKER_ID := "mission:target"


func is_active() -> bool:
	return active_id != ""


func current_step() -> Dictionary:
	if not is_active():
		return {}
	return (def["steps"] as Array)[step_index]


func current_type() -> StepType:
	if not is_active():
		return null
	return StepTypes.get_type(String(current_step()["type"]))


## Beginnt eine Mission (schon geprüft) beim Schritt `index` (nach dem Laden eines Spielstands nicht beim ersten).
func start(mission: Dictionary, index := 0, resumed := false) -> void:
	def = mission
	active_id = String(mission["id"])
	mission_time = 0.0
	_finishing = false
	sys.on_mission_started(active_id, resumed)
	_begin_step(index)


func _begin_step(index: int) -> void:
	step_index = index
	st = {}
	step_time = 0.0
	var step := current_step()
	var type := current_type()
	for ev in type.events_for(step):
		sys.listen(String(ev))
	type.start(sys, step, st)
	_last_text = ""
	_last_counter = ""
	refresh_display(true)
	sys.on_step_started(step_index)


## Jedes Bild (nicht, solange das Spiel angehalten ist).
func tick(dt: float) -> void:
	if not is_active() or _finishing:
		return
	mission_time += dt
	step_time += dt
	var step := current_step()
	var type := current_type()
	var done := type.tick(sys, step, st, dt)
	if not is_active():
		return                          # die Art hat die Mission scheitern lassen
	if done:
		complete_step()
		return
	if step.has("time") and not type.handles_time() and step_time >= float(step["time"]):
		fail("time")
		return
	var limit := float(def.get("time_limit", 0.0))
	if limit > 0.0 and mission_time >= limit:
		fail("time")
		return
	refresh_display(false)


## Ein Ereignis (von `sys` weitergegeben): geht an den aktuellen Schritt, wenn er darauf wartet.
func step_event(event_name: String, data := {}) -> void:
	if not is_active() or _finishing:
		return
	var step := current_step()
	var type := current_type()
	if not type.events_for(step).has(event_name):
		return
	if type.on_event(sys, step, st, StringName(event_name), data):
		complete_step()
	else:
		refresh_display(false)


## Der Schritt ist erledigt: weiter zum nächsten oder Erfolg.
func complete_step() -> void:
	if not is_active() or _finishing:
		return
	var type := current_type()
	var step := current_step()
	var done_text := type.text(sys, step, st)
	type.finish(sys, step, st)
	sys.on_step_done(done_text)
	var next := step_index + 1
	var steps: Array = def["steps"]
	while next < steps.size() and StepTypes.get_type(String(steps[next]["type"])).skip(sys, steps[next]):
		next += 1                       # Auftrag 56: was der Spieler längst getan hat, fragt die Mission nicht noch einmal
	if next >= steps.size():
		finish(true, "")
	else:
		_begin_step(next)


func fail(reason: String) -> void:
	finish(false, reason)


## Beendet die Mission. `silent` = ohne Ereignisse und Anzeige (Neues Spiel, Laden).
func finish(success: bool, reason: String, silent := false) -> void:
	if not is_active() or _finishing:
		return
	_finishing = true
	var type := current_type()
	if type != null:
		type.finish(sys, current_step(), st)
	var finished := def
	var id := active_id
	active_id = ""
	def = {}
	st = {}
	_remove_marker()
	_finishing = false
	if not silent:
		sys.on_mission_finished(id, finished, success, reason)
	else:
		sys.on_mission_cleared()


## Satz, Zähler und Marker des aktuellen Schritts neu lesen. `force` = auch, wenn sich nichts geändert hat.
func refresh_display(force: bool) -> void:
	if not is_active():
		return
	var step := current_step()
	var type := current_type()
	var txt := type.text(sys, step, st)
	var ctr := type.counter(sys, step, st)
	if step.has("time") and not type.handles_time() and ctr == "":
		ctr = StepTypes.clock(float(step["time"]) - step_time)
	var limit := float(def.get("time_limit", 0.0))
	if limit > 0.0 and ctr == "":
		ctr = StepTypes.clock(limit - mission_time)
	if force or txt != _last_text:
		sys.on_goal_changed(txt, ctr, force or txt != _last_text)
	elif ctr != _last_counter:
		sys.on_counter_changed(ctr)
	_last_text = txt
	_last_counter = ctr
	_update_marker(step, type)


func _update_marker(step: Dictionary, type: StepType) -> void:
	var t: Variant = type.target(sys, step, st)
	var label := String(step.get("label", def.get("title", "")))
	if t == null:
		_remove_marker()
		return
	var key := ""
	if t is Node3D:
		key = "n%d" % (t as Node3D).get_instance_id()
		if key != _marker_key:
			Events.send("marker_add", {"id": MARKER_ID, "node": t, "label": label, "kind": "mission"})
	else:
		var v := t as Vector3
		key = "p%.1f,%.1f" % [v.x, v.z]
		if key != _marker_key:
			Events.send("marker_add", {"id": MARKER_ID, "pos": v, "label": label, "kind": "mission"})
	_marker_key = key


func _remove_marker() -> void:
	if _marker_key != "":
		Events.send("marker_remove", {"id": MARKER_ID})
		_marker_key = ""


## Der Text eines Schritts ohne Laufzeit-Zustand (für die Liste in der Übersicht).
func step_text(step: Dictionary) -> String:
	var type := StepTypes.get_type(String(step.get("type", "")))
	return type.text(sys, step, {}) if type != null else String(step.get("text", ""))
