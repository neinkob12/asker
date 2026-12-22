class_name StepTypes
extends RefCounted
## Das Register der Arten von Zielen (Auftrag 54, Gerüst). Die eingebauten stehen unten als kleine Klassen; neue meldet man
## mit `StepTypes.register(name, StepType-Objekt)` an (siehe godot/docs/missionen.md). Jede Art ist 10 bis 30 Zeilen.

static var _types: Dictionary = {}


static func register(type_name: String, type: StepType) -> void:
	_types[type_name] = type


static func get_type(type_name: String) -> StepType:
	_ensure()
	return _types.get(type_name, null)


static func names() -> Array:
	_ensure()
	var keys := _types.keys()
	keys.sort()
	return keys


static func _ensure() -> void:
	if not _types.is_empty():
		return
	register("goto", GotoStep.new())
	register("hold", HoldStep.new())
	register("wait", WaitStep.new())
	register("talk", TalkStep.new())
	register("event", EventStep.new())
	register("sell", SellStep.new())
	register("enter_vehicle", EnterVehicleStep.new())
	register("deliver", DeliverStep.new())
	register("escape", EscapeStep.new())


## Entfernung in der Ebene (x, z), Höhe zählt nicht; liegt einer der Punkte unten in der Station, kommt der Weg hinunter dazu.
static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() + (WorldDepth.WAY if WorldDepth.apart(a, b) else 0.0)


## Passt die Fahrweise des Spielers zu `mode`? "foot" (zu Fuß), "vehicle" (Auto oder Rad), "car", "bike", "any".
static func mode_ok(sys: Node, mode: String) -> bool:
	var m: String = sys.player_mode()
	match mode:
		"foot":
			return m == ""
		"vehicle":
			return m != ""
		"car", "bike":
			return m == mode
	return true


## Zeit als "1:42".
static func clock(seconds: float) -> String:
	var s := maxi(int(ceilf(seconds)), 0)
	return "%d:%02d" % [floori(s / 60.0), s % 60]


# --- hingehen ---

class GotoStep extends StepType:
	func validate(sys: Node, step: Dictionary) -> String:
		if not step.has("at") and not step.has("pos"):
			return "braucht 'at' (Ort) oder 'pos' ([x, z])"
		if sys.resolve(step) == null:
			return "Ort unbekannt"
		return ""

	func tick(sys: Node, step: Dictionary, _st: Dictionary, _dt: float) -> bool:
		var p: Variant = sys.resolve(step)
		if p == null:
			return false
		var radius := float(step.get("radius", GameBalance.GOTO_RADIUS))
		return StepTypes.flat_distance(sys.player_pos(), p) <= radius and StepTypes.mode_ok(sys, String(step.get("mode", "any")))

	func text(sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Geh zu %s" % sys.place_name(step)))

	func target(sys: Node, step: Dictionary, _st: Dictionary) -> Variant:
		return sys.resolve(step)


# --- eine Weile bleiben ---

class HoldStep extends StepType:
	func validate(sys: Node, step: Dictionary) -> String:
		if not step.has("seconds"):
			return "braucht 'seconds'"
		if not step.has("at") and not step.has("pos"):
			return "braucht 'at' (Ort) oder 'pos' ([x, z])"
		return "" if sys.resolve(step) != null else "Ort unbekannt"

	func tick(sys: Node, step: Dictionary, st: Dictionary, dt: float) -> bool:
		var p: Variant = sys.resolve(step)
		if p == null:
			return false
		if StepTypes.flat_distance(sys.player_pos(), p) <= float(step.get("radius", GameBalance.GOTO_RADIUS)) \
				and StepTypes.mode_ok(sys, String(step.get("mode", "any"))):
			st["t"] = float(st.get("t", 0.0)) + dt
		return float(st.get("t", 0.0)) >= float(step["seconds"])

	func text(sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Bleib bei %s" % sys.place_name(step)))

	func counter(_sys: Node, step: Dictionary, st: Dictionary) -> String:
		return StepTypes.clock(float(step["seconds"]) - float(st.get("t", 0.0)))

	func target(sys: Node, step: Dictionary, _st: Dictionary) -> Variant:
		return sys.resolve(step)


# --- warten ---

class WaitStep extends StepType:
	func required() -> Array:
		return ["seconds"]

	func tick(_sys: Node, step: Dictionary, st: Dictionary, dt: float) -> bool:
		st["t"] = float(st.get("t", 0.0)) + dt
		return float(st["t"]) >= float(step["seconds"])

	func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Warte kurz"))

	func counter(_sys: Node, step: Dictionary, st: Dictionary) -> String:
		return StepTypes.clock(float(step["seconds"]) - float(st.get("t", 0.0)))


# --- eine Figur ansprechen ---

class TalkStep extends StepType:
	func required() -> Array:
		return ["target"]

	func validate(sys: Node, step: Dictionary) -> String:
		return "" if sys.contacts.has_contact(String(step["target"])) else "Kontakt '%s' unbekannt" % step["target"]

	func events_for(_step: Dictionary) -> Array:
		return ["contact_talked"]

	func on_event(_sys: Node, step: Dictionary, _st: Dictionary, _event: StringName, data: Dictionary) -> bool:
		return String(data.get("contact", "")) == String(step["target"])

	func text(sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Sprich mit %s" % sys.contacts.display_name(String(step["target"]))))

	func target(sys: Node, step: Dictionary, _st: Dictionary) -> Variant:
		return sys.contacts.figure(String(step["target"]))


# --- auf ein Ereignis warten ---

class EventStep extends StepType:
	func required() -> Array:
		return ["event"]

	func events_for(step: Dictionary) -> Array:
		return [String(step["event"])]

	func on_event(_sys: Node, step: Dictionary, st: Dictionary, _event: StringName, data: Dictionary) -> bool:
		if not StepTypes.matches(step.get("where", {}), data):
			return false
		st["n"] = int(st.get("n", 0)) + 1
		return int(st["n"]) >= int(step.get("count", 1))

	func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Warte auf %s" % step["event"]))

	func counter(_sys: Node, step: Dictionary, st: Dictionary) -> String:
		var c := int(step.get("count", 1))
		return "%d von %d" % [int(st.get("n", 0)), c] if c > 1 else ""

	func target(sys: Node, step: Dictionary, _st: Dictionary) -> Variant:
		return sys.resolve(step) if (step.has("at") or step.has("pos")) else null


# --- verkaufen ---

class SellStep extends StepType:
	func validate(_sys: Node, step: Dictionary) -> String:
		return "" if (step.has("grams") or step.has("count")) else "braucht 'grams' (Menge) oder 'count' (Anzahl Verkäufe)"

	func events_for(_step: Dictionary) -> Array:
		return ["sale_made"]

	func on_event(_sys: Node, step: Dictionary, st: Dictionary, _event: StringName, data: Dictionary) -> bool:
		if step.has("grams"):
			st["n"] = int(st.get("n", 0)) + int(data.get("grams", 0))
			return int(st["n"]) >= int(step["grams"])
		st["n"] = int(st.get("n", 0)) + 1
		return int(st["n"]) >= int(step["count"])

	func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		if step.has("text"):
			return String(step["text"])
		return "Verkaufe %d g" % int(step["grams"]) if step.has("grams") else "Mach %d Verkäufe" % int(step["count"])

	func counter(_sys: Node, step: Dictionary, st: Dictionary) -> String:
		var key := "grams" if step.has("grams") else "count"
		return "%d von %d%s" % [int(st.get("n", 0)), int(step[key]), " g" if key == "grams" else ""]


# --- in ein Fahrzeug steigen ---

class EnterVehicleStep extends StepType:
	func events_for(_step: Dictionary) -> Array:
		return ["vehicle_entered"]

	func on_event(_sys: Node, step: Dictionary, st: Dictionary, _event: StringName, data: Dictionary) -> bool:
		var src := String(data.get("source", ""))
		var want: Variant = step.get("source", "any")
		var wanted: Array = want if want is Array else [want]
		var fits := false
		for w in wanted:
			match String(w):
				"any":
					fits = true
				"stolen":
					fits = fits or src == "parked" or src == "traffic"
				_:
					fits = fits or src == String(w)
		if not fits:
			return false
		st["n"] = int(st.get("n", 0)) + 1
		return int(st["n"]) >= int(step.get("count", 1))

	func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Steig in ein Fahrzeug"))

	func counter(_sys: Node, step: Dictionary, st: Dictionary) -> String:
		var c := int(step.get("count", 1))
		return "%d von %d" % [int(st.get("n", 0)), c] if c > 1 else ""


# --- ein Paket abholen und hinbringen ---

class DeliverStep extends StepType:
	func required() -> Array:
		return ["pickup", "drop"]

	func validate(sys: Node, step: Dictionary) -> String:
		for k in ["pickup", "drop"]:
			if sys.resolve({"at": step[k]}) == null:
				return "Ort '%s' unbekannt" % step[k]
		return ""

	func handles_time() -> bool:
		return true

	func start(sys: Node, step: Dictionary, st: Dictionary) -> void:
		st["phase"] = 0
		st["t"] = 0.0
		sys.spawn_parcel(String(step.get("item", "Paket")), sys.resolve({"at": step["pickup"]}),
				func() -> void: sys.runner.step_event("parcel_taken"))

	func on_event(sys: Node, _step: Dictionary, st: Dictionary, event: StringName, _data: Dictionary) -> bool:
		if event == &"parcel_taken" and int(st.get("phase", 0)) == 0:
			st["phase"] = 1
			sys.remove_parcel()
		return false

	func events_for(_step: Dictionary) -> Array:
		return ["parcel_taken"]

	func tick(sys: Node, step: Dictionary, st: Dictionary, dt: float) -> bool:
		if int(st.get("phase", 0)) != 1:
			return false
		st["t"] = float(st.get("t", 0.0)) + dt
		var limit := float(step.get("time", 0.0))
		if limit > 0.0 and float(st["t"]) >= limit:
			sys.runner.fail("time")
			return false
		var p: Variant = sys.resolve({"at": step["drop"]})
		return p != null and StepTypes.flat_distance(sys.player_pos(), p) <= float(step.get("radius", GameBalance.GOTO_RADIUS))

	func text(sys: Node, step: Dictionary, st: Dictionary) -> String:
		if int(st.get("phase", 0)) == 0:
			return String(step.get("pickup_text", "Hol das %s bei %s ab" % [step.get("item", "Paket"), sys.place_name({"at": step["pickup"]})]))
		return String(step.get("text", "Bring das %s zu %s" % [step.get("item", "Paket"), sys.place_name({"at": step["drop"]})]))

	func counter(_sys: Node, step: Dictionary, st: Dictionary) -> String:
		var limit := float(step.get("time", 0.0))
		if int(st.get("phase", 0)) == 1 and limit > 0.0:
			return StepTypes.clock(limit - float(st.get("t", 0.0)))
		return ""

	func target(sys: Node, step: Dictionary, st: Dictionary) -> Variant:
		return sys.resolve({"at": step["pickup"] if int(st.get("phase", 0)) == 0 else step["drop"]})

	func finish(sys: Node, _step: Dictionary, _st: Dictionary) -> void:
		sys.remove_parcel()


# --- die Polizei abhängen ---

class EscapeStep extends StepType:
	func tick(sys: Node, step: Dictionary, st: Dictionary, dt: float) -> bool:
		if sys.attention() < float(step.get("below", 20.0)):
			st["t"] = float(st.get("t", 0.0)) + dt
		else:
			st["t"] = 0.0
		return float(st["t"]) >= float(step.get("seconds", 10.0))

	func text(_sys: Node, step: Dictionary, _st: Dictionary) -> String:
		return String(step.get("text", "Hänge die Polizei ab"))

	func counter(_sys: Node, step: Dictionary, st: Dictionary) -> String:
		return StepTypes.clock(float(step.get("seconds", 10.0)) - float(st.get("t", 0.0)))


## Passt ein Ereignis zum Filter? Jeder Eintrag in `where` muss stimmen: ein Wert (gleich), eine Liste (einer davon) oder ein
## Dictionary mit ">=", "<=", ">", "<", "!=". Felder, die es nicht gibt oder die Knoten sind, passen nur auf "!=".
static func matches(where: Variant, data: Dictionary) -> bool:
	if not (where is Dictionary):
		return true
	for key in (where as Dictionary):
		var want: Variant = where[key]
		var have: Variant = data.get(key, null)
		if want is Dictionary:
			for op in (want as Dictionary):
				var v: Variant = want[op]
				match String(op):
					">=":
						if not (have != null and float(have) >= float(v)):
							return false
					"<=":
						if not (have != null and float(have) <= float(v)):
							return false
					">":
						if not (have != null and float(have) > float(v)):
							return false
					"<":
						if not (have != null and float(have) < float(v)):
							return false
					"!=":
						if have == v:
							return false
		elif want is Array:
			if not (want as Array).has(have):
				return false
		elif have != want:
			return false
	return true
