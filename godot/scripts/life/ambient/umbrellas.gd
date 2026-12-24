extends Node
## Passanten bei Regen (Auftrag 55, Strang `life`): Schirme, schnelleres Gehen, Unterstellen.
##   - Schirm: ein Prop am Modell der Figur (Stiel und Dach, Meshes und Materialien geteilt), nur nahe am Spieler und höchstens
##     `UMBRELLA_MAX`; wer einen trägt, ist je Figur fest (aus dem Namen), nicht gewürfelt.
##   - Eile: `walk_factor` der Passanten wird bei Regen angehoben und danach wieder auf den Ausgangswert gesetzt.
##   - Unterstellen: einige gehen zu einer Ladentür (Tür der Läden aus data/shops.json, vor der Tür auf dem Gehweg) und warten dort;
##     wie lange, bestimmt die Figur selbst (ihr Zeitvertreib im Stehen), dann geht sie weiter.
## Das System fasst nur öffentliche Felder und Methoden der Passanten an (`go_to`, `state`, `walk_factor`, `role`).

const B := preload("res://scripts/life/ambient/life_balance.gd")
const COLORS := [Color(0.10, 0.12, 0.2), Color(0.55, 0.12, 0.14), Color(0.12, 0.28, 0.4), Color(0.08, 0.08, 0.09),
		Color(0.2, 0.36, 0.22), Color(0.72, 0.62, 0.2), Color(0.36, 0.16, 0.38)]

var game: Node
var roofs: Array = []                     # Markisen in der Nähe (Ereignis `rain_roofs`, Auftrag 69)
var shelters: Array = []                  # Vector3, auf dem Navigationsnetz
var carrying := {}                        # Pedestrian -> Node3D (Schirm)
var sheltering := {}                      # Pedestrian -> Sekunden seit dem Losgehen
var hurried: Array = []                   # Pedestrian mit angehobenem Tempo
var stats := {"umbrellas_added": 0, "umbrellas_removed": 0, "sheltered": 0}
var _canopy: Mesh
var _pole: Mesh
var _mats: Array = []
var _timer := 0.0
var _rain := 0.0


func setup(g: Node) -> void:
	game = g
	name = "Regenschirme"
	# Marke: Das Straßenleben besitzt die Schirme der Passanten, die Figuren (`person_life.gd`) zeigen dann keine eigenen
	add_to_group("umbrella_owner")
	_build_meshes()
	_find_shelters()


func _build_meshes() -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = B.UMBRELLA_RADIUS
	c.height = 0.2
	c.radial_segments = 10
	c.rings = 1
	_canopy = c
	var p := CylinderMesh.new()
	p.top_radius = 0.008
	p.bottom_radius = 0.008
	p.height = 1.0
	p.radial_segments = 5
	_pole = p
	for col in COLORS:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.85
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats.append(m)


## Unterstellplätze: vor den Türen der Läden (Auftrag 54: data/shops.json, Tür und Blickrichtung nach außen), auf das Gehnetz gelegt.
func _find_shelters() -> void:
	shelters.clear()
	var f := FileAccess.open("res://data/shops.json", FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY or game == null or game.peds == null or game.peds.region == null:
		return
	var map: RID = game.peds.region.get_world_3d().navigation_map
	for s in data.get("shops", []):
		var door: Array = s["door"]
		var face: Array = s.get("facing", [0, 0])
		var want := Vector3(float(door[0]) + float(face[0]) * 0.9, 0.0, -(float(door[1]) + float(face[1]) * 0.9))
		var q := NavPoints.closest(map, want)
		if Vector2(q.x - want.x, q.z - want.z).length() < 1.6:
			shelters.append(q)


func tick(rain: float, dt: float) -> void:
	_rain = rain
	_timer -= dt
	if _timer > 0.0:
		return
	_timer = B.WEATHER_CHECK_EVERY
	if game == null or game.peds == null:
		return
	var origin: Vector3 = game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO
	var raining := rain >= B.UMBRELLA_MIN_RAIN
	for ped in _all_peds():
		if not is_instance_valid(ped) or ped.model == null:
			continue
		var dist := Vector2(ped.global_position.x - origin.x, ped.global_position.z - origin.z).length()
		var below := WorldDepth.is_below(ped.global_position)          # unten in der Station bleibt es trocken (Auftrag 62)
		_umbrella_for(ped, dist, raining and not below)
		_hurry_for(ped, 0.0 if below else rain)
	_shelter_pass(origin, rain)
	_cleanup()


## Gehende, wartende, stehende Passanten dürfen einen Schirm tragen; wer liegt, kämpft, flieht oder sitzt, nicht.
## Alle Passanten (die des Kerns und die anderen Figuren des Spiels in der Gruppe `pedestrians`).
func _all_peds() -> Array:
	return get_tree().get_nodes_in_group("pedestrians")


func _fit(ped: Node) -> bool:
	if ped.role != "civil" or ped.dead or ped.knocked_out:
		return false
	var st: int = int(ped.state)
	return st == Pedestrian.State.WANDER or st == Pedestrian.State.PAUSE or st == Pedestrian.State.ORDER or st == Pedestrian.State.STAND


func _share_of(ped: Node) -> bool:
	return absi(String(ped.name).hash()) % 100 < int(B.UMBRELLA_SHARE * 100.0)


func _umbrella_for(ped: Node, dist: float, raining: bool) -> void:
	var has := carrying.has(ped)
	var want := raining and dist <= B.UMBRELLA_RANGE and _fit(ped) and _share_of(ped) and not sheltering.has(ped)
	if want and not roofs.is_empty() and int(ped.state) != Pedestrian.State.WANDER and _under_roof(ped.global_position):
		want = false                       # steht im Trockenen (wer nur darunter durchgeht, lässt ihn auf)
	if want and not has and carrying.size() < B.UMBRELLA_MAX:
		carrying[ped] = _make_umbrella(ped)
		stats["umbrellas_added"] += 1
	elif has and (not want and (not raining or dist > B.UMBRELLA_RANGE * 1.3 or not _fit(ped) or (not roofs.is_empty() and _under_roof(ped.global_position)))):
		_drop(ped)


func _under_roof(p: Vector3) -> bool:
	for r: Dictionary in roofs:
		var q := (r["xf"] as Transform3D).affine_inverse() * p
		if absf(q.x) < float(r["half"]) and q.z > float(r["back"]) and q.z < float(r["front"]):
			return true
	return false


func _make_umbrella(ped: Node) -> Node3D:
	var root := Node3D.new()
	root.name = "Regenschirm"
	root.add_to_group("life_umbrellas")
	var mat: StandardMaterial3D = _mats[int(absf(float(String(ped.name).hash())) / 7.0) % _mats.size()]
	var side := 0.2 if ped.main_right else -0.2
	var canopy := MeshInstance3D.new()
	canopy.mesh = _canopy
	canopy.material_override = mat
	canopy.position = Vector3(side * 0.8, B.UMBRELLA_HEIGHT - 0.08, 0.1)
	canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(canopy)
	var pole := MeshInstance3D.new()
	pole.mesh = _pole
	pole.material_override = _mats[3]
	var low := 0.9
	pole.position = Vector3(side * 0.9, (low + B.UMBRELLA_HEIGHT) * 0.5, 0.1)
	pole.scale = Vector3(1, (B.UMBRELLA_HEIGHT - low), 1)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pole)
	# Das Modell der Figur skaliert mit der Körpergröße; der Schirm soll nicht mitschrumpfen oder wachsen
	var inv := 1.0 / maxf(ped.model.scale.x, 0.5)
	root.scale = Vector3(inv, inv, inv)
	ped.model.add_child(root)
	return root


func _drop(ped: Variant) -> void:             # `ped` kann schon freigegeben sein (dann zählt nur der Schirm)
	var u: Variant = carrying.get(ped)
	carrying.erase(ped)
	if is_instance_valid(u):
		(u as Node3D).queue_free()
	stats["umbrellas_removed"] += 1


func _hurry_for(ped: Node, rain: float) -> void:
	if ped.role != "civil":
		return
	var has := hurried.has(ped)
	if rain >= B.HURRY_MIN_RAIN and not has:
		ped.set_meta("life_walk", float(ped.walk_factor))
		ped.walk_factor = float(ped.walk_factor) * B.HURRY_FACTOR * (1.0 + 0.1 * float(rain > 0.9))
		hurried.append(ped)
	elif rain < B.HURRY_MIN_RAIN * 0.6 and has:
		_calm(ped)


func _calm(ped: Node) -> void:
	if ped.has_meta("life_walk"):
		ped.walk_factor = float(ped.get_meta("life_walk"))
		ped.remove_meta("life_walk")
	hurried.erase(ped)


func _shelter_pass(origin: Vector3, rain: float) -> void:
	# Wer sich untergestellt hat, aber wieder geht oder abgelenkt wurde, zählt nicht mehr mit
	for ped in sheltering.keys():
		if not is_instance_valid(ped) or not _fit(ped) or float(sheltering[ped]) > B.SHELTER_TRACK_SECONDS:
			sheltering.erase(ped)
		else:
			sheltering[ped] = float(sheltering[ped]) + B.WEATHER_CHECK_EVERY
	if rain < B.SHELTER_MIN_RAIN or shelters.is_empty() or sheltering.size() >= B.SHELTER_MAX:
		return
	var spots: Array = []
	for s in shelters:
		if Vector2(s.x - origin.x, s.z - origin.z).length() < B.SHELTER_SPOT_RANGE:
			spots.append(s)
	if spots.is_empty():
		return
	for ped in _all_peds():
		if sheltering.size() >= B.SHELTER_MAX:
			break
		if not is_instance_valid(ped) or sheltering.has(ped) or not _fit(ped) or WorldDepth.is_below(ped.global_position):
			continue
		# nur wer gerade geht oder wartet (nicht sitzt, nicht angesprochen wird, nichts anderes tut)
		if int(ped.state) != Pedestrian.State.WANDER and int(ped.state) != Pedestrian.State.PAUSE:
			continue
		if Vector2(ped.global_position.x - origin.x, ped.global_position.z - origin.z).length() > B.SHELTER_RANGE:
			continue
		if int(absf(float(String(ped.name).hash())) / 3.0) % 100 >= int(B.SHELTER_SHARE * 100.0):
			continue
		var best: Vector3 = spots[0]
		var best_d := 1.0e9
		for s in spots:
			var d := Vector2(s.x - ped.global_position.x, s.z - ped.global_position.z).length()
			if d < best_d:
				best_d = d
				best = s
		ped.go_to(best, Pedestrian.WALK_SPEED * 1.5)
		sheltering[ped] = 0.0
		stats["sheltered"] += 1


func _cleanup() -> void:
	for ped in carrying.keys():
		if not is_instance_valid(ped):
			carrying.erase(ped)
	for ped in hurried.duplicate():
		if not is_instance_valid(ped):
			hurried.erase(ped)


## Alles zurücknehmen (Wetter aus, System entladen).
func clear_all() -> void:
	for ped in carrying.keys():
		_drop(ped)
	for ped in hurried.duplicate():
		if is_instance_valid(ped):
			_calm(ped)
	hurried.clear()
	sheltering.clear()


func _exit_tree() -> void:
	clear_all()
