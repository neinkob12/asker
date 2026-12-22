class_name SneakStep
extends StepType
## Ziel „unauffällig bringen“ (Auftrag 56): Tasche aufnehmen (`pickup`), zu `drop` bringen, ohne dass die Aufmerksamkeit über
## `JOB_SNEAK_LIMIT` steigt. Solange man sie trägt, meldet das Ereignis `smuggle_carry {on}`, dass man riecht; dann stellt `DealSystem`
## die Streife auf den geraden Weg und lässt Beamte in der Nähe schneller aufmerksam werden.


func required() -> Array:
	return ["pickup", "drop"]


func validate(sys: Node, step: Dictionary) -> String:
	for k in ["pickup", "drop"]:
		if sys.resolve({"at": step[k]}) == null:
			return "Ort '%s' unbekannt" % step[k]
	return ""


func events_for(_step: Dictionary) -> Array:
	return ["parcel_taken"]


func start(sys: Node, step: Dictionary, st: Dictionary) -> void:
	st["phase"] = 0
	sys.spawn_parcel(String(step.get("item", "Tasche")), sys.resolve({"at": step["pickup"]}), func() -> void: sys.runner.step_event("parcel_taken"))


func on_event(sys: Node, step: Dictionary, st: Dictionary, event: StringName, _data: Dictionary) -> bool:
	if event == &"parcel_taken" and int(st.get("phase", 0)) == 0:
		st["phase"] = 1
		sys.remove_parcel()
		Events.send("smuggle_carry", {"on": true, "from": sys.resolve({"at": step["pickup"]}), "to": sys.resolve({"at": step["drop"]})})
	return false


func tick(sys: Node, step: Dictionary, st: Dictionary, _dt: float) -> bool:
	if int(st.get("phase", 0)) != 1:
		return false
	if sys.attention() >= DealBalance.JOB_SNEAK_LIMIT:
		sys.runner.fail("Du bist aufgefallen und hast die Tasche fallen lassen.")
		return false
	return StepTypes.flat_distance(sys.player_pos(), sys.resolve({"at": step["drop"]})) <= GameBalance.GOTO_RADIUS


func text(sys: Node, step: Dictionary, st: Dictionary) -> String:
	if int(st.get("phase", 0)) == 0:
		return "Hol die Tasche bei %s" % sys.place_name({"at": step["pickup"]})
	return "Unauffällig zu %s, Streifen meiden" % sys.place_name({"at": step["drop"]})


func counter(sys: Node, _step: Dictionary, st: Dictionary) -> String:
	return "%d %%" % int(sys.attention() / DealBalance.JOB_SNEAK_LIMIT * 100.0) if int(st.get("phase", 0)) == 1 else ""


func target(sys: Node, step: Dictionary, st: Dictionary) -> Variant:
	return sys.resolve({"at": step["pickup"] if int(st.get("phase", 0)) == 0 else step["drop"]})


func finish(sys: Node, _step: Dictionary, _st: Dictionary) -> void:
	sys.remove_parcel()
	Events.send("smuggle_carry", {"on": false})
