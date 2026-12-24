extends Node3D
## Licht aus Schaufenstern und von Schildern auf Gehweg und Straße (Auftrag 68, docs/platz/licht.md): Die Fronten leuchten im Bestand nur
## selbst, sie beleuchten nichts. Hier wandern wenige Lichter ohne Schatten zu den nächsten Fronten rund um den Platz und blenden dort ein.

const COUNT := 16
const REACH := 48.0                      # so weit vor der Kamera
const TICK := 0.5
const FADE := 1.6                        # je Sekunde
const OPEN := 4.5                        # Stärke bei offenem Laden
const SHUT := 0.8                       # Rollgitter unten: nur noch das Schild
const WARM := [Color(1.0, 0.78, 0.54), Color(1.0, 0.86, 0.68), Color(0.90, 0.94, 1.0), Color(1.0, 0.70, 0.42)]

var night := 0.0
var shops: Node
var _slots: Array = []                   # {light, key, w, want}
var _t := 0.0
var _kinds := {}                         # Front -> Ladenart (für die Öffnungszeiten)


func setup(s: Node) -> void:
	shops = s
	name = "Ladenlicht"
	for i in COUNT:
		var l := OmniLight3D.new()
		l.omni_range = 11.0
		l.omni_attenuation = 1.3
		l.light_size = 0.0
		l.light_specular = 0.18
		l.light_volumetric_fog_energy = 0.35
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_slots.append({"light": l, "key": "", "w": 0.0, "want": 0.0})


func off() -> void:
	for s: Dictionary in _slots:
		s["light"].visible = false
		s["w"] = 0.0
		s["key"] = ""


func tick(delta: float) -> void:
	if night < 0.05:
		if _slots[0]["w"] > 0.0 or _slots[0]["light"].visible:
			off()
		return
	_t -= delta
	if _t <= 0.0:
		_t = TICK
		_assign()
	for s: Dictionary in _slots:
		var l: OmniLight3D = s["light"]
		var goal := float(s["want"])
		s["w"] = move_toward(float(s["w"]), goal, delta * FADE)
		l.light_energy = float(s["w"]) * night
		l.visible = l.light_energy > 0.01


func _assign() -> void:
	var cam := get_viewport().get_camera_3d()
	var fronts := get_tree().get_first_node_in_group("shop_fronts")
	if cam == null or fronts == null:
		return
	var c := cam.global_position + -cam.global_basis.z * 14.0      # was vor einem liegt, zählt mehr
	var near: Array = []
	for it: Dictionary in fronts.items:
		var p := Vector3(float(it["x"]), 0.0, float(it["z"]))
		var d := Vector2(p.x - c.x, p.z - c.z).length()
		if d < REACH and PlatzLook.mask(p) > 0.3:
			near.append([d, String(it["key"])])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var want := {}
	for i in mini(near.size(), COUNT):
		want[near[i][1]] = true
	for s: Dictionary in _slots:
		if s["key"] != "" and want.has(s["key"]):
			want.erase(s["key"])
			s["want"] = _strength(s["key"])
		else:
			s["want"] = 0.0
	for s: Dictionary in _slots:
		if want.is_empty():
			break
		if float(s["want"]) > 0.0 or float(s["w"]) > 0.01:
			continue                         # erst ausblenden, dann umziehen
		var key: String = want.keys()[0]
		want.erase(key)
		s["key"] = key
		var it: Dictionary = fronts.item(key)
		var out := Vector3(sin(float(it["yaw"])), 0.0, cos(float(it["yaw"])))
		var l: OmniLight3D = s["light"]
		l.position = Vector3(float(it["x"]), 2.35, float(it["z"])) + out * 1.1
		l.light_color = WARM[absi(hash(key)) % WARM.size()]
		s["want"] = _strength(key)


func _strength(key: String) -> float:
	if shops == null or not is_instance_valid(shops) or shops.get("front") == null:
		return SHUT
	if _kinds.is_empty():
		for e: Dictionary in shops.front._list:
			_kinds[String(e["key"])] = e["kind_def"]
	if not _kinds.has(key):
		return SHUT
	return OPEN if bool(shops.call("open_def", _kinds[key])) else SHUT
