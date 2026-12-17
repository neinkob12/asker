class_name Contacts
extends Node
## Kontakte (Auftrag 54, Gerüst): Leute der Spielwelt als Daten, mit Beziehung von -100 bis 100. Jeder Kontakt kann als Figur
## (`Pedestrian`, steht still) an einem Ort stehen und mit E angesprochen werden. Alle Namen sind erfunden.
##
## Ein Eintrag in `DEFS`:  id, name, role (kurz, "Hehler"), text (was die Figur sagt, wenn kein Auftrag da ist), seed
## (Aussehen), place (Name aus MissionDefs.PLACES) oder x, z, optional yaw (Blickrichtung in Grad), demo (nur mit Vorführung).

const DEFS := {
	"kalle": {
		"name": "Kalle Brandt", "role": "Hehler am Platz", "seed": 7741, "x": -1.0, "z": 26.0, "yaw": 200.0, "demo": true,
		"text": "Ich kenne hier jeden, und jeder kennt mich. Wenn du Arbeit suchst, sag Bescheid.",
	},
	"tilda": {
		"name": "Tilda Weidner", "role": "Kioskbesitzerin", "seed": 5532, "x": -16.0, "z": 40.0, "yaw": 90.0, "demo": true,
		"text": "Schönes Wetter für Geschäfte aller Art. Ich habe nichts gesehen, falls jemand fragt.",
	},
}

const WORDS := [
	[-100, "Feind"], [-60, "Abgeneigt"], [-20, "Kühl"], [20, "Neutral"], [45, "Bekannt"], [70, "Vertraut"], [90, "Freund"],
]

var sys: Node
var defs := {}                 # id -> Dictionary
var relations := {}            # id -> int
var figures := {}              # id -> Pedestrian
var _handlers := {}            # id -> Handler (hält das Objekt am Leben)
var _homes := {}               # id -> Vector3
var _check_timer := 0.0


## Das Objekt, das E auslöst (Meta `interactable` an der Figur).
class Handler extends RefCounted:
	var contacts: Contacts
	var id := ""

	func interact_hint(_player: Node) -> String:
		return "E  Mit %s reden" % contacts.display_name(id)

	func interact(_player: Node) -> void:
		contacts.sys.on_contact_interact(id)


func setup(system: Node, demo_enabled: bool) -> void:
	sys = system
	for id in DEFS:
		var d: Dictionary = (DEFS[id] as Dictionary).duplicate(true)
		d["id"] = id
		if bool(d.get("demo", false)) and not demo_enabled:
			continue
		defs[id] = d


## Meldet einen weiteren Kontakt an (Daten wie in `DEFS`); stellt die Figur sofort hin, wenn das Spiel schon läuft.
func add_contact(d: Dictionary) -> void:
	defs[String(d["id"])] = d
	if sys != null and sys.game != null and sys.game.game_ready:
		spawn(String(d["id"]))


func has_contact(id: String) -> bool:
	return defs.has(id)


func ids() -> Array:
	return defs.keys()


func display_name(id: String) -> String:
	return String((defs.get(id, {}) as Dictionary).get("name", id))


func role_of(id: String) -> String:
	return String((defs.get(id, {}) as Dictionary).get("role", ""))


func text_of(id: String) -> String:
	return String((defs.get(id, {}) as Dictionary).get("text", ""))


func figure(id: String) -> Node3D:
	var f: Variant = figures.get(id, null)
	return f if (f != null and is_instance_valid(f)) else null


func relation(id: String) -> int:
	return int(relations.get(id, 0))


func add_relation(id: String, amount: int) -> int:
	var v := clampi(relation(id) + amount, -100, 100)
	relations[id] = v
	return v


func relation_word(value: int) -> String:
	var out := String(WORDS[0][1])
	for w in WORDS:
		if value >= int(w[0]):
			out = String(w[1])
	return out


## Stellt alle Figuren hin (nach dem Start des Spiels; Orte rasten auf die Navigationsfläche ein).
func spawn_all() -> void:
	for id in defs:
		spawn(String(id))


func spawn(id: String) -> void:
	if figure(id) != null or not defs.has(id):
		return
	var d: Dictionary = defs[id]
	var pos: Vector3 = sys.snap(Vector3(float(d.get("x", 0.0)), 0.0, float(d.get("z", 0.0))))
	var ped := Pedestrian.new()
	ped.name = "Kontakt_%s" % id
	sys.game.add_child(ped)
	ped.setup(int(d.get("seed", 1)), {}, "dealer")
	ped.remove_from_group("pedestrians")             # wandert nicht, gehört nicht dem Passanten-Manager
	ped.add_to_group("protected")                    # Auftraggeber sterben nicht (Schüsse und Drohungen prallen ab)
	ped.global_position = pos
	ped.stand_still(false)
	ped.look_yaw = deg_to_rad(float(d.get("yaw", 0.0)))
	ped.model.rotation.y = ped.look_yaw
	var h := Handler.new()
	h.contacts = self
	h.id = id
	_handlers[id] = h
	ped.set_meta("interactable", h)
	ped.set_meta("contact_id", id)
	figures[id] = ped
	_homes[id] = pos


func _process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = 1.5
	# Wer weggestoßen wurde oder nach dem Aufstehen losläuft, geht zurück an seinen Platz; wer verschwunden ist, steht neu da
	for id in figures.keys():
		var ped: Variant = figures[id]
		if ped == null or not is_instance_valid(ped):
			figures.erase(id)
			spawn(String(id))
			continue
		var p := ped as Pedestrian
		var home: Vector3 = _homes[id]
		if p.state in [Pedestrian.State.RAGDOLL, Pedestrian.State.GETUP, Pedestrian.State.KO, Pedestrian.State.STAGGER,
				Pedestrian.State.ORDER, Pedestrian.State.FIGHT]:
			continue
		if p.state != Pedestrian.State.STAND or Vector2(p.global_position.x - home.x, p.global_position.z - home.z).length() > 2.5:
			p.go_to(home)


# --- Spielstand ---

func save() -> Dictionary:
	return {"relations": relations.duplicate()}


func load_state(d: Dictionary) -> void:
	relations = {}
	var r: Dictionary = d.get("relations", {})
	for k in r:
		relations[String(k)] = clampi(int(r[k]), -100, 100)


func reset() -> void:
	relations = {}
