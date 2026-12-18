class_name ActorStream
extends Node
## Laden nach Bedarf für Passanten (Auftrag 55, Strang `stream`, Teil Akteure): Jeder Passant hat ein Ragdoll aus PhysicalBone3D,
## deren Körper ruhend der Animation folgen. Das kostet Kollisionspaare und Physikzeit, auch ohne Zuschauer (gemessen: etwa 500
## aktive Körper und 3 000 Paare bei 50 Figuren). Hier gilt:
##   * Weit vom Betrachter (`StreamBalance.BONE_RADIUS`) und ohne Sturz sind die Formen der Knochen abgeschaltet.
##   * Fällt, taumelt oder stirbt die Figur (oder ist sie näher), gehen sie im selben oder im nächsten Physikschritt wieder an.
##     Dieser Knoten läuft mit Vorrang vor allem anderen; ein Sturz beginnt in einem Schritt mit der Figur selbst, danach prüft
##     `_physics_process` zuerst. Der erste Schritt eines Sturzes läuft höchstens ein Bild ohne Knochenformen (die Knochen hängen
##     da noch an der stehenden Figur).
##   * Die Meshes der Figuren bekommen eine Sichtweite (`PED_RANGE`) mit Überblenden: ferne Figuren werden nicht gezeichnet
##     und nicht skinniert.
## Gelesen wird die Gruppe `pedestrians` (alle Passanten, auch Kunden, Verkäufer, Beamte). Fehlt der Knoten, bleibt alles wie vorher.

## Zustände, in denen die Knochenkörper gebraucht werden (Treffer, Sturz, Aufstehen, liegen).
const NEEDS_BONES := ["RAGDOLL", "GETUP", "KO", "DEAD", "STAGGER"]

static var stats := {"peds": 0, "bones_off": 0, "bones_total": 0, "ranged": 0, "reenabled": 0}

var enabled := true
var viewpoint := Vector3.ZERO
var entries := {}                        # Instanz-ID -> {"ped": Pedestrian, "shapes": Array[CollisionShape3D], "off": bool}
var _tick := 0.0
var _needs := []                         # Zahlenwerte der Zustände aus NEEDS_BONES (aus der Enum des Passanten gelesen)


func _init() -> void:
	add_to_group("stream_actors")
	name = "Akteure"
	process_priority = -90
	process_physics_priority = -90


## Die Zahlenwerte der Zustände liest der Streamer erst zur Laufzeit aus dem Skript des Passanten (kein `Pedestrian.State` im Text:
## sonst zöge das Übersetzen dieses Skripts das des Passanten nach, und der braucht Autoloads, die in Prüfskripten noch fehlen).
func _resolve_states(ped: Object) -> void:
	var scr := ped.get_script() as GDScript
	if scr == null:
		return
	var states = scr.get_script_constant_map().get("State")
	if states is Dictionary:
		for n in NEEDS_BONES:
			if (states as Dictionary).has(n):
				_needs.append(int((states as Dictionary)[n]))


func _physics_process(_delta: float) -> void:
	if not enabled:
		return
	# Zuerst: wer jetzt Knochenkörper braucht, bekommt sie vor dem Physikschritt zurück
	for id in entries:
		var e: Dictionary = entries[id]
		if bool(e["off"]):
			var ped = e["ped"]
			if not is_instance_valid(ped):
				continue
			if _needs.has(int(ped.get("state"))):
				_set_bones(e, true)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = StreamBalance.ACTOR_TICK
	if not enabled:
		return
	viewpoint = StreamCells.find_view(self, viewpoint)
	_scan()
	var off_n := 0
	var total := 0
	for id in entries.keys():
		var e: Dictionary = entries[id]
		var ped_ref = e["ped"]
		if not is_instance_valid(ped_ref):
			entries.erase(id)
			continue
		var ped := ped_ref as Node3D
		var d := Vector2(ped.global_position.x - viewpoint.x, ped.global_position.z - viewpoint.z).length()
		# an → erst jenseits von Radius + Hysterese aus; aus → wieder an, sobald näher als der Radius
		var threshold := StreamBalance.BONE_RADIUS if bool(e["off"]) else StreamBalance.BONE_RADIUS + StreamBalance.BONE_HYSTERESIS
		# ohne bekannte Zustände (Skript des Passanten unlesbar) bleiben die Formen an
		var want_off := not _needs.is_empty() and d > threshold and not _needs.has(int(ped.get("state")))
		if want_off != bool(e["off"]):
			_set_bones(e, not want_off)
		total += (e["shapes"] as Array).size()
		if bool(e["off"]):
			off_n += (e["shapes"] as Array).size()
	stats["peds"] = entries.size()
	stats["bones_off"] = off_n
	stats["bones_total"] = total


## Neue Passanten aufnehmen: Knochenformen merken und Sichtweite der Meshes setzen.
func _scan() -> void:
	for p in get_tree().get_nodes_in_group("pedestrians"):
		var id := p.get_instance_id()
		if entries.has(id):
			continue
		var ped := p as Node3D
		if _needs.is_empty():
			_resolve_states(ped)
		var shapes: Array = []
		var sim = ped.get("ragdoll")
		if sim != null and is_instance_valid(sim):
			for b in (sim as Node).get_children():
				for c in b.get_children():
					if c is CollisionShape3D:
						shapes.append(c)
		entries[id] = {"ped": ped, "shapes": shapes, "off": false}
		var model = ped.get("model")
		if model != null:
			_range_meshes(model as Node)


func _range_meshes(n: Node) -> void:
	var mi := n as MeshInstance3D
	if mi != null and mi.visibility_range_end <= 0.0:
		mi.visibility_range_end = StreamBalance.PED_RANGE
		mi.visibility_range_end_margin = StreamBalance.FADE_MARGIN
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		stats["ranged"] += 1
	for c in n.get_children():
		_range_meshes(c)


func _set_bones(e: Dictionary, on: bool) -> void:
	if on and bool(e["off"]):
		stats["reenabled"] += 1       # egal, ob der Physikschritt oder der Takt sie zuerst zurückholt
	e["off"] = not on
	for s in e["shapes"]:
		if is_instance_valid(s):
			(s as CollisionShape3D).disabled = not on


## Prüfhilfe: alles sofort an (`enabled = false`) oder neu rechnen.
func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		for id in entries:
			if bool(entries[id]["off"]):
				_set_bones(entries[id], true)
	_tick = 0.0
