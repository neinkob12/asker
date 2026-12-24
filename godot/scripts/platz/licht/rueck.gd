extends Node3D
## Zurückfallendes Licht am Vorzeige-Platz (Auftrag 68, docs/platz/licht.md): zwei VoxelGI-Netze (fein am Platz, grob über die Karte), dazu
## Reflexionssonden am Platz. VoxelGI steht fest in der Welt, also zieht beim Laufen nichts nach; Grundlage ist tools/build_licht.gd.
## SDFGI ist es nicht geworden: Der Software-Treiber liefert dafür Schwarz (auch in einer Szene aus zwei Kästen), es ließ sich nicht prüfen.

const NETS := ["karte", "platz"]
## Sonden: Mitte, Größe des Kastens, für den sie gelten
const PROBES := [
	[Vector3(-4.0, 4.5, 26.0), Vector3(96.0, 40.0, 78.0)],         # der Platz
	[Vector3(-29.5, 4.0, -66.0), Vector3(26.0, 34.0, 84.0)],       # Anfang der Severinstraße
	[Vector3(0.0, 4.5, 80.0), Vector3(120.0, 40.0, 44.0)],         # Straße im Süden
]
const REFRESH := 0.12                    # so viel muss sich das Licht ändern, bis eine Sonde neu fotografiert

var _nets: Array[VoxelGI] = []
var _probes: Array[ReflectionProbe] = []
var _seen := []                          # Lichtwert, mit dem die Sonde fotografiert hat
var _on := false


func setup() -> void:
	name = "Ruecklicht"


## Erst beim ersten Einschalten: Die Netze kosten auch unsichtbar Grafikspeicher.
func _build() -> void:
	for key: String in NETS:
		var path := "res://assets/platz/licht/voxel_%s.res" % key
		if not ResourceLoader.exists(path):
			continue
		var gi := VoxelGI.new()
		gi.name = key
		gi.data = load(path)
		gi.data.use_two_bounces = true
		gi.data.energy = 1.4
		gi.data.bias = 1.5
		gi.data.normal_bias = 1.6
		var box: AABB = gi.data.get_bounds()
		gi.size = box.size
		gi.position = box.get_center()
		gi.visible = false
		add_child(gi)
		_nets.append(gi)
	for p: Array in PROBES:
		var r := ReflectionProbe.new()
		r.position = p[0]
		r.size = p[1]
		r.box_projection = true
		r.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		r.update_mode = ReflectionProbe.UPDATE_ONCE
		r.max_distance = 220.0
		r.enable_shadows = false
		r.blend_distance = 6.0
		r.visible = false
		add_child(r)
		_probes.append(r)
		_seen.append(-1.0)


## Bewegte Lichter (Laternen, Scheinwerfer) rechnen nicht mit: Sonst müsste das ganze Netz bei jeder Bewegung neu beleuchtet werden.
func _plain_light(n: Node) -> void:
	if n is Light3D and not n is DirectionalLight3D:
		(n as Light3D).light_bake_mode = Light3D.BAKE_DISABLED


func apply(on: bool, high: bool) -> void:
	var want := on and high
	if want and _nets.is_empty():
		_build()
	if want and not get_tree().node_added.is_connected(_plain_light):
		get_tree().node_added.connect(_plain_light)
		for l: Node in get_tree().root.find_children("*", "Light3D", true, false):
			_plain_light(l)
	elif not want and get_tree().node_added.is_connected(_plain_light):
		get_tree().node_added.disconnect(_plain_light)
	_on = want
	for g in _nets:
		g.visible = want
	for r in _probes:
		r.visible = want


## Höchstens eine Sonde je Aufruf fotografiert neu, wenn sich die Helligkeit (`light`) oder das Wetter seitdem deutlich geändert hat.
func tick(light: float) -> void:
	if not _on:
		return
	for i in _probes.size():
		var was := float(_seen[i])
		if was < 0.0 or absf(light - was) > REFRESH * maxf(maxf(light, was), 0.05):
			_seen[i] = light
			_probes[i].max_distance = 219.0 if _probes[i].max_distance > 219.5 else 220.0      # jede Änderung löst die Aufnahme aus
			return
