class_name MissionDefs
extends RefCounted
## Alle Missionen als Daten (Auftrag 54, Gerüst). Eine neue Mission ist ein Eintrag in `MISSIONS`, ohne Code.
## Felder und alle Arten von Zielen: godot/docs/missionen.md.

## Benannte Orte (Godot-Koordinaten x, z in Metern). Beim Start rastet jeder auf die nächste begehbare Stelle ein.
const PLACES := {
	"hinterhof": {"name": "dem Hinterhof an der Westseite", "x": -26.0, "z": 50.0},
	"ecke": {"name": "der Nordostecke", "x": 4.5, "z": 11.0},
}

const MISSIONS := {
	"demo_paket": {
		"id": "demo_paket",
		"title": "Paket für die Ecke",
		"demo": true,                                  # Vorführung des Gerüsts, abschaltbar (--nodemo)
		"giver": "kalle",
		"offer_text": "Im Hinterhof an der Westseite liegt ein Paket. Bring es zügig zur Nordostecke, dann verkaufst du "
				+ "zweimal Ware, damit es nach Alltag aussieht. Danach zahle ich dich aus.",
		"steps": [
			{"type": "deliver", "pickup": "hinterhof", "drop": "ecke", "time": GameBalance.DEMO_DELIVER_SECONDS,
					"item": "Paket", "pickup_text": "Hol das Paket im Hinterhof ab", "text": "Bring das Paket zur Nordostecke"},
			{"type": "sell", "count": GameBalance.DEMO_SALES, "text": "Verkaufe Ware an Kunden"},
			{"type": "talk", "target": "kalle", "text": "Geh zurück zu Kalle",
					"line": "Na also, es geht doch. Hier, dein Anteil. Man sieht sich."},
		],
		"reward": {"dirty": GameBalance.DEMO_REWARD_DIRTY, "relation": {"kalle": GameBalance.DEMO_REWARD_RELATION}},
		"penalty": {"relation": {"kalle": -5}},
		"fail_on": ["died", "arrested"],
		"repeatable": false,
	},
}


## Alle eingebauten Missionen (Kopie, damit niemand die Konstante verändert).
static func all() -> Dictionary:
	return MISSIONS.duplicate(true)


## Prüft eine Mission und gibt die Fehler als Liste zurück (leer = in Ordnung). `sys` ist das Gerüst-System.
static func validate(def: Dictionary, sys: Node) -> Array:
	var errors: Array = []
	var id := String(def.get("id", ""))
	if id == "":
		errors.append("Mission ohne 'id'")
	if String(def.get("title", "")) == "":
		errors.append("'%s': Titel fehlt" % id)
	var steps: Variant = def.get("steps", null)
	if not (steps is Array) or (steps as Array).is_empty():
		errors.append("'%s': 'steps' fehlt oder ist leer" % id)
		return errors
	var giver := String(def.get("giver", ""))
	if giver != "" and not sys.contacts.has_contact(giver):
		errors.append("'%s': Auftraggeber '%s' unbekannt" % [id, giver])
	var i := 0
	for step in (steps as Array):
		i += 1
		if not (step is Dictionary):
			errors.append("'%s' Schritt %d: kein Dictionary" % [id, i])
			continue
		var type_name := String((step as Dictionary).get("type", ""))
		var type := StepTypes.get_type(type_name)
		if type == null:
			errors.append("'%s' Schritt %d: unbekannte Art '%s' (bekannt: %s)" % [id, i, type_name, ", ".join(StepTypes.names())])
			continue
		for field in type.required():
			if not (step as Dictionary).has(field):
				errors.append("'%s' Schritt %d (%s): Feld '%s' fehlt" % [id, i, type_name, field])
		if errors.is_empty() or true:
			var problem := type.validate(sys, step)
			if problem != "":
				errors.append("'%s' Schritt %d (%s): %s" % [id, i, type_name, problem])
	return errors
