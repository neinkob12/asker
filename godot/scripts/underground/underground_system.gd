class_name UndergroundSystem
extends Node3D
## U-Bahn (Auftrag 62): die Station „Südtor“ unter dem Chlodwigplatz. Man geht die Treppen hinunter, ohne Taste und ohne Ladebild.
## Dieses System hängt die Station ein und regelt den Übergang: Licht, Klang, was gezeichnet wird, das Wegenetz unten und „unten“ als Ort
## für alle anderen (`WorldDepth`). Beschreibung: docs/ubahn.md. Startangabe `--unten=halle|bahnsteig|treppe` stellt den Spieler hinein.

const STATIONS := ["res://data/underground/suedtor.json"]
const SHOW_DIST := 46.0                   # so nah an einem Eingang ist die Station von oben gebaut zu sehen
const STAIR_DIST := 130.0                 # so weit sieht man die obersten Stufen
const CITY_UP := -2.3                     # höher als das (Auge) kann man die Stadt sehen
const PASS_VIEW := 7.0                    # so weit hinter dem Fuß der Treppe sieht man noch hinaus
const PEOPLE_DIST := 35.0
const LINK_COST := 14.0                   # Umweg unter der Erde lohnt nur, wer auch dorthin will

var game: Node
var stations: Array[UndergroundStation] = []
var station: UndergroundStation
var moves: UndergroundMoves
var people: UndergroundPeople
var sound: UndergroundSound
var region: NavigationRegion3D
var below := false                        # Kamera ist unten
var depth := 0.0                          # 0 oben, 1 ganz unten (weich entlang der Treppe)
var city_on := true
var station_on := true
var stats := {"switches": 0}
var _top: DirectionalLight3D
var _hidden: Array[Node3D] = []
var _clock := 0.0
var _slow := 0.0


func setup(g: Node) -> void:
	game = g
	WorldDepth.clear()
	for path: String in STATIONS:
		var st := UndergroundStation.new()
		add_child(st)
		st.build(path)
		stations.append(st)
		var zones: Array[PackedVector2Array] = []
		var z: Dictionary = st.data["zones"]
		for ring: Array in [z["hall"], z["box"], z["lift"]] + (z["stairs"] as Array) + (z["passages"] as Array):
			zones.append(_ring(ring))
		WorldDepth.register(zones)
		_add_occluder(st)
	station = stations[0]
	moves = UndergroundMoves.new()
	moves.name = "Bewegtes"
	add_child(moves)
	moves.build(station)
	sound = UndergroundSound.new()
	sound.name = "Klang"
	add_child(sound)
	sound.build(station, game)
	people = UndergroundPeople.new()
	people.name = "Leute"
	add_child(people)
	people.build(station, game)
	_add_nav()
	_add_light()
	Events.on("cheats_collect", _on_cheats)
	Events.on("game_ready", _on_ready)


func _exit_tree() -> void:
	Events.off("cheats_collect", _on_cheats)
	Events.off("game_ready", _on_ready)
	WorldDepth.clear()
	NavPoints.setup_under(null)
	if game != null and is_instance_valid(game) and game.get("day_night") != null:
		game.day_night.under = 0.0


static func _ring(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in a:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


# ------------------------------------------------------------------------------------------------ Aufbau

func _add_occluder(st: UndergroundStation) -> void:
	var d: Dictionary = st.data["occluder"]
	var v := PackedVector3Array()
	for p: Array in d["points"]:
		v.append(Vector3(float(p[0]), float(d["y"]), float(p[1])))
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(v, PackedInt32Array(d["tris"]))
	var o := OccluderInstance3D.new()
	o.name = "Verdeckung"
	o.occluder = occ
	st.add_child(o)


## Wegenetz unten auf den Ebenen 1 und 2, die Treppen zur Straße nur auf Ebene 2: Spaziergänger kommen nicht von selbst herunter, wer ein
## Ziel hat (Polizei, Verfolger, Flucht), schon.
func _add_nav() -> void:
	var mesh := load("res://data/underground/suedtor_nav.res") as NavigationMesh
	if mesh == null:
		return
	region = NavigationRegion3D.new()
	region.name = "Netz_unten"
	region.navigation_mesh = mesh
	region.navigation_layers = Pedestrian.NAV_WALK | Pedestrian.NAV_STREET
	add_child(region)
	NavPoints.setup_under(mesh)
	for s: Dictionary in station.data["stairs"]:
		var dir := UndergroundStation.vec(s["dir"])
		var top := UndergroundStation.vec(s["top"]) + dir * 0.9          # erste Stufe
		var l := NavigationLink3D.new()
		l.start_position = NavPoints.closest_any(get_world_3d().navigation_map, top - dir * 1.4)
		l.end_position = _nearest_under(top + dir * 0.7)
		l.bidirectional = true
		l.enter_cost = LINK_COST
		l.navigation_layers = Pedestrian.NAV_STREET
		add_child(l)
		s["link"] = [l.start_position, l.end_position]


func _nearest_under(p: Vector3) -> Vector3:
	return NavPoints.under_point(p)


## Licht für Figuren und Dinge unten: weich von oben. Die Station selbst hat ihr Licht im Bild, sie liegt auf einer eigenen Ebene.
func _add_light() -> void:
	_top = DirectionalLight3D.new()
	_top.name = "Deckenlicht"
	_top.rotation = Vector3(deg_to_rad(-72.0), deg_to_rad(25.0), 0)
	_top.light_color = Color(0.86, 0.96, 1.0)
	_top.light_energy = 0.0
	_top.light_cull_mask = 0xFFFFF & ~UndergroundLook.LAYER
	_top.shadow_enabled = false
	_top.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_top.visible = false
	add_child(_top)
	for l: Variant in [game.get("sun"), game.get("moon")]:
		if l is DirectionalLight3D:
			(l as DirectionalLight3D).light_cull_mask &= ~UndergroundLook.LAYER


func _on_ready(_d: Dictionary) -> void:
	_hidden.clear()
	_hidden.append(game.world)
	for key: String in ["traffic", "tram", "shops"]:
		if game.systems.get(key) is Node3D:
			_hidden.append(game.systems[key])
	var want := String(game.args.get("unten", ""))
	if want != "":
		var at: Dictionary = {"halle": station.data["nodes"]["inA"], "bahnsteig": station.data["wait_spots"][12], "treppe": station.data["stairs"][0]["top"]}
		game.player.global_position = UndergroundStation.vec(at.get(want, at["halle"])) + Vector3(0, 0.2, 0)


# ------------------------------------------------------------------------------------------------ Takt

func _process(delta: float) -> void:
	if game == null or game.get("day_night") == null or game.get("player") == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	refresh(cam.global_position)
	_clock += delta
	var near := near_station(cam.global_position, SHOW_DIST)
	moves.near = below or near
	sound.depth = depth
	sound.tick(delta, below or near, below)
	people.tick(delta, below or near_station(cam.global_position, PEOPLE_DIST))
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.5
		_update_boards()
		_update_sky()
	if below:
		_update_shadows(cam.global_position)


## Alles, was von der Lage der Kamera abhängt; springt sofort richtig (Laden, Hinversetzen, Prüfskripte).
func refresh(eye: Vector3) -> void:
	below = WorldDepth.is_below(eye) or (eye.y < 0.0 and WorldDepth.over_station(eye))
	depth = smoothstep(-0.3, -3.4, eye.y) if below else 0.0
	game.day_night.under = depth
	_top.visible = depth > 0.02
	_top.light_energy = 0.62 * depth
	_set_city(not below or eye.y > CITY_UP or _sees_out(eye))
	_set_station(eye)


## Steht das Auge auf einer Treppe zur Straße oder kurz dahinter im Gang?
func _sees_out(eye: Vector3) -> bool:
	if eye.y < float(station.data["levels"]["hall"]) + 0.4:
		return false
	for s: Dictionary in station.data["stairs"]:
		var q := eye - UndergroundStation.vec(s["end"])
		var d := UndergroundStation.vec(s["dir"])
		var along := q.dot(d)
		if along > -float(s["len"]) - 1.0 and along < PASS_VIEW and absf(q.dot(d.cross(Vector3.UP))) < float(s["half"]) + 1.5:
			return true
	return false


func _set_city(on: bool) -> void:
	if on == city_on:
		return
	city_on = on
	stats["switches"] += 1
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = on


func near_station(eye: Vector3, dist: float) -> bool:
	var e := Vector2(eye.x, eye.z)
	for s: Dictionary in station.data["stairs"]:
		if e.distance_to(Vector2(float(s["top"][0]), float(s["top"][2]))) < dist:
			return true
	var c := UndergroundStation.vec(station.data["lift"]["center"])
	return e.distance_to(Vector2(c.x, c.z)) < dist


func _set_station(eye: Vector3) -> void:
	var on := below or near_station(eye, SHOW_DIST)
	var stairs := on or near_station(eye, STAIR_DIST)
	(station.parts["zugang"] as Node3D).visible = stairs
	if on == station_on:
		return
	station_on = on
	for k: String in station.parts:
		if k != "zugang":
			(station.parts[k] as Node3D).visible = on
	for l in station.labels:
		l.visible = on
	moves.visible = on


func _update_boards() -> void:
	if not station_on:
		return
	for l in station.labels:
		var t := UndergroundTexts.board(String(l.get_meta("kind")), GameState.hour)
		if l.text != t:
			l.text = t


## Tageslicht für Oberlicht und Treppen: Himmel und ein Teil der Sonne, wie sie gerade scheinen.
func _update_sky() -> void:
	var dn: DayNight = game.day_night
	var c := dn.sky_mat.sky_horizon_color.lerp(dn.sky_mat.sky_top_color, 0.4) if dn.sky_mat != null else Color(0.4, 0.45, 0.5)
	var day := 1.0 - dn.night
	var grey := c.get_luminance()                    # von oben kommt auch, was Häuser und Pflaster zurückwerfen: weniger blau als der Himmel selbst
	c = c.lerp(Color(grey * 1.04, grey, grey * 0.94), 0.65)
	station.look.set_sky(c * (0.5 + 0.35 * day) + Color(0.02, 0.018, 0.014))


## Weiche Schatten unter den nächsten Figuren (der Shader der Station malt sie auf den Boden).
func _update_shadows(eye: Vector3) -> void:
	var list: Array = []
	for g: String in ["player", "pedestrians"]:
		for n in get_tree().get_nodes_in_group(g):
			var p := n as Node3D
			if p != null and p.visible and p.global_position.y < 0.0:
				var d := p.global_position.distance_squared_to(eye)
				if d < 1600.0:
					list.append([d, p.global_position])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := PackedVector4Array()
	for i in mini(list.size(), 24):
		var q: Vector3 = list[i][1]
		out.append(Vector4(q.x, q.y, q.z, 0.42))
	var n := out.size()
	out.resize(24)
	station.look.solid.set_shader_parameter("leute", out)
	station.look.solid.set_shader_parameter("leute_zahl", n)


func _on_cheats(d: Dictionary) -> void:
	d["place"].call("U-Bahn: Halle", UndergroundStation.vec(station.data["nodes"]["inA"]))
	d["place"].call("U-Bahn: Bahnsteig", UndergroundStation.vec(station.data["wait_spots"][14]))
	d["place"].call("U-Bahn: Treppe Bonner Straße", UndergroundStation.vec(station.data["stairs"][0]["top"]))
