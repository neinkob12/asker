extends Node3D
## Tauben am Platz und nachts selten Krähen (Auftrag 55, Strang `life`). Ein Schwarm hat eine Futterstelle (einen von mehreren Orten
## auf dem Gehnetz in der Nähe des Platzes), läuft dort herum, pickt und gurrt. Kommt der Spieler zu nah (zu Fuß schneller, mit
## Rad oder Auto schon früher), fährt ein Fahrzeug schnell vorbei oder fällt ein Schuss, fliegen sie auf, kreisen eine Weile
## (Boids light: Zusammenhalt, Abstand, Rückkehr zur Futterstelle) und landen wieder, oft an einem anderen Ort.
## Gezeichnet mit drei MultiMeshes (Körper, linker und rechter Flügel), je Vogel ein Eintrag; keine Physik, keine Szenenknoten je Vogel.
## Alle Würfe aus einem eigenen Generator mit festem Samen. Nachts (PIGEON_NIGHT) schlafen die Tauben (unsichtbar, nicht gerechnet).

const B := preload("res://scripts/life/ambient/life_balance.gd")

enum Mode { GROUND, FLY, LAND, GONE }

class Bird:
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var heading := 0.0                 # Blickrichtung (Bogenmaß um Y, 0 = +Z)
	var mode := 0
	var crow := false
	var tint := Color(1, 1, 1)
	var flap := 0.0                    # Flügelphase
	var timer := 0.0                   # bis zur nächsten Entscheidung (am Boden) bzw. bis zur Landung (in der Luft)
	var peck := 0.0                    # Pick-Bewegung, 1 → 0
	var walk_dir := Vector2.ZERO
	var home := 0
	var height := 6.0
	var target := Vector3.ZERO
	var coo_timer := 5.0
	var seed_phase := 0.0
	var leave := -1.0                  # Restzeit bis zum Ausblenden (zur Schlafenszeit), -1 = läuft nicht

var game: Node
var system: Node                       # life_system (für Ton, Stunde)
var birds: Array = []
var homes: Array = []                  # Vector3
var active_home := 0
var stats := {"scatters": 0, "landings": 0, "coos": 0, "caws": 0}
var enabled_now := false               # gerade sichtbar und gerechnet (Tageszeit, Entfernung)

var _rng := RandomNumberGenerator.new()
var _body: MultiMeshInstance3D
var _wing_l: MultiMeshInstance3D
var _wing_r: MultiMeshInstance3D
var _scan := 0.0
var _relocate := B.PIGEON_HOME_RELOCATE
var _player_prev := Vector3.ZERO
var _player_speed := 0.0
var _crow_day := -1
var _crows_tonight := false
var _hour_cache := 12.0
var _scatter_wait := 0.0
var _rain_gone := false                # bei kräftigem Regen suchen sie Schutz (unsichtbar), mit Hysterese


func setup(sys: Node) -> void:
	system = sys
	game = sys.game
	name = "Tauben"
	_rng.seed = 5516
	_find_homes()
	_build_meshes()
	_spawn()
	Events.on("weapon_fired", _on_shot)
	Events.on("crime", _on_crime)
	set_process(true)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_shot)
	Events.off("crime", _on_crime)


# ------------------------------------------------------------------------------------------------ Aufbau

## Futterstellen: Punkte auf dem Gehnetz nahe dem Start (Platz), mit Abstand zueinander.
func _find_homes() -> void:
	homes.clear()
	var origin: Vector3 = game.spawn_point if game.get("spawn_point") != null else Vector3.ZERO
	var map := RID()
	if game.get("peds") != null and game.peds != null and game.peds.region != null:
		map = game.peds.region.get_world_3d().navigation_map
	if map.is_valid():
		var tries := 0
		while homes.size() < 5 and tries < 400:
			tries += 1
			var p := NavigationServer3D.map_get_random_point(map, 1, true)
			if Vector2(p.x - origin.x, p.z - origin.z).length() > 55.0:
				continue
			var near := false
			for h in homes:
				if Vector2(h.x - p.x, h.z - p.z).length() < 16.0:
					near = true
			if not near:
				homes.append(p)
	if homes.is_empty():
		homes.append(origin)
	# Die erste Futterstelle liegt am Platz selbst (nahe dem Start)
	if map.is_valid():
		homes[0] = NavigationServer3D.map_get_closest_point(map, origin + Vector3(6.0, 0.0, 4.0))


func _build_meshes() -> void:
	var body := _make_body_mesh()
	var wl := _make_wing_mesh(-1.0)
	var wr := _make_wing_mesh(1.0)
	var count := B.PIGEON_COUNT + B.CROW_COUNT
	_body = _make_mmi("Koerper", body, count)
	_wing_l = _make_mmi("FluegelL", wl, count)
	_wing_r = _make_mmi("FluegelR", wr, count)


func _make_mmi(node_name: String, mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.top_level = true
	add_child(mmi)
	return mmi


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var c := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
			Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	var faces := [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]
	var shade := [0.82, 0.82, 0.9, 0.9, 1.0, 0.6]
	for fi in 6:
		var f: Array = faces[fi]
		var col := Color(color.r * shade[fi], color.g * shade[fi], color.b * shade[fi])
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(center + c[f[idx]])


func _make_body_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := B.PIGEON_SIZE
	_box(st, Vector3(0, 0.07, 0) * s, Vector3(0.38, 0.30, 0.9) * s, Color(0.55, 0.56, 0.6))            # Rumpf
	_box(st, Vector3(0, 0.17, 0.5) * s, Vector3(0.26, 0.26, 0.28) * s, Color(0.42, 0.45, 0.52))        # Kopf und Hals
	_box(st, Vector3(0, 0.15, 0.68) * s, Vector3(0.07, 0.06, 0.14) * s, Color(0.85, 0.65, 0.55))       # Schnabel
	_box(st, Vector3(0, 0.09, -0.55) * s, Vector3(0.28, 0.06, 0.4) * s, Color(0.36, 0.38, 0.44))       # Schwanz
	_box(st, Vector3(0.1, -0.1, 0.0) * s, Vector3(0.05, 0.22, 0.05) * s, Color(0.7, 0.35, 0.4))        # Beine
	_box(st, Vector3(-0.1, -0.1, 0.0) * s, Vector3(0.05, 0.22, 0.05) * s, Color(0.7, 0.35, 0.4))
	return st.commit()


func _make_wing_mesh(side: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := B.PIGEON_SIZE
	_box(st, Vector3(side * 0.42, 0.0, -0.05) * s, Vector3(0.84, 0.04, 0.55) * s, Color(0.48, 0.5, 0.56))
	return st.commit()


func _spawn() -> void:
	birds.clear()
	for i in B.PIGEON_COUNT + B.CROW_COUNT:
		var b := Bird.new()
		b.crow = i >= B.PIGEON_COUNT
		b.home = 0 if not b.crow else min(1, homes.size() - 1)
		b.pos = _random_near(homes[b.home], B.PIGEON_HOME_RADIUS * 0.7)
		b.heading = _rng.randf() * TAU
		b.mode = Mode.GROUND if not b.crow else Mode.GONE
		b.timer = _rng.randf_range(0.5, 3.0)
		b.seed_phase = _rng.randf() * TAU
		b.coo_timer = _rng.randf_range(B.PIGEON_COO_EVERY[0], B.PIGEON_COO_EVERY[1])
		var g := _rng.randf_range(0.85, 1.12)
		b.tint = Color(g, g, g * (1.0 + 0.05 * float(i % 3 == 0))) if not b.crow else Color(0.12, 0.12, 0.14) / 0.6
		if not b.crow and i % 5 == 0:
			b.tint = Color(1.25, 1.2, 1.15)        # hellere Taube
		birds.append(b)


func _random_near(center: Vector3, radius: float) -> Vector3:
	var a := _rng.randf() * TAU
	var r := sqrt(_rng.randf()) * radius
	return Vector3(center.x + cos(a) * r, center.y, center.z + sin(a) * r)


# ------------------------------------------------------------------------------------------------ Umgebung

func _player_pos() -> Vector3:
	return game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO


func _sleeping_hour(h: float) -> bool:
	var a: float = B.PIGEON_NIGHT[0]
	var b2: float = B.PIGEON_NIGHT[1]
	return h >= a or h < b2


func _crow_hour(h: float) -> bool:
	var a: float = B.CROW_HOURS[0]
	var b2: float = B.CROW_HOURS[1] - 24.0
	return h >= a or h < b2


## Stellt Tag und Nacht ein: tagsüber Tauben, nachts (manchmal) Krähen.
func _update_presence(hour: float) -> void:
	var day := GameState.day
	if day != _crow_day:
		_crow_day = day
		_crows_tonight = (absi(day * 7919 + 13) % 100) < 55
	for b: Bird in birds:
		if b.crow:
			var want := B.CROWS_ENABLED and _crows_tonight and _crow_hour(hour) and not _rain_gone
			if want and b.mode == Mode.GONE:
				b.mode = Mode.GROUND
				b.home = clampi(1 + (birds.find(b) % 2), 0, homes.size() - 1)
				b.pos = _random_near(homes[b.home], 4.0)
			elif not want and (b.mode == Mode.GROUND or b.mode == Mode.LAND):
				_fly_away(b)
		else:
			var want_p := not _sleeping_hour(hour) and not _rain_gone
			if want_p and b.mode == Mode.GONE:
				b.mode = Mode.GROUND
				b.home = active_home
				b.pos = _random_near(homes[b.home], B.PIGEON_HOME_RADIUS * 0.8)
			elif not want_p and (b.mode == Mode.GROUND or b.mode == Mode.LAND):
				_fly_away(b)


## Tauben schlafen nachts, Krähen sind nur in manchen Nächten da: wer jetzt nicht da sein soll, landet nicht mehr und verschwindet.
func _must_leave(b: Bird) -> bool:
	if _rain_gone:
		return true
	if b.crow:
		return not (B.CROWS_ENABLED and _crows_tonight and _crow_hour(_hour_cache))
	return _sleeping_hour(_hour_cache)


func _fly_away(b: Bird) -> void:
	b.mode = Mode.FLY
	b.leave = B.PIGEON_LEAVE_TIME
	b.timer = 2.0
	b.height = 9.0
	b.vel = Vector3(cos(b.heading), 0.5, sin(b.heading)) * B.PIGEON_FLY_SPEED


## Hat sich der Vogel am Boden zu weit ab- oder aufgelöst (GONE nach dem Flug in der Nacht), wird er ausgeblendet.
func _retire_flyers(delta: float) -> void:
	for b: Bird in birds:
		if b.mode == Mode.GONE:
			continue
		if not _must_leave(b):
			b.leave = -1.0
			continue
		if b.mode == Mode.FLY or b.mode == Mode.LAND:
			if b.leave < 0.0:
				b.leave = B.PIGEON_LEAVE_TIME
			b.leave -= delta
			if b.leave <= 0.0:
				b.mode = Mode.GONE
				b.leave = -1.0


# ------------------------------------------------------------------------------------------------ Schreck

func scatter(b: Bird, from: Vector3) -> void:
	if b.mode != Mode.GROUND and b.mode != Mode.LAND:
		return
	b.mode = Mode.FLY
	b.timer = _rng.randf_range(B.PIGEON_FLY_TIME[0], B.PIGEON_FLY_TIME[1])
	b.height = _rng.randf_range(B.PIGEON_FLOCK_HEIGHT[0], B.PIGEON_FLOCK_HEIGHT[1])
	var away := Vector3(b.pos.x - from.x, 0.0, b.pos.z - from.z)
	if away.length() < 0.1:
		away = Vector3(cos(b.heading), 0, sin(b.heading))
	away = away.normalized().rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7))
	b.vel = away * B.PIGEON_FLY_SPEED * _rng.randf_range(0.75, 1.0) + Vector3(0, 3.0, 0)
	b.flap = _rng.randf() * TAU
	b.peck = 0.0
	stats["scatters"] += 1


func scatter_all(from: Vector3, radius: float) -> int:
	var n := 0
	for b: Bird in birds:
		if b.mode == Mode.GROUND and Vector2(b.pos.x - from.x, b.pos.z - from.z).length() <= radius:
			scatter(b, from)
			n += 1
	if n > 0:
		_wing_sound(from)
	return n


func _wing_sound(at: Vector3) -> void:
	if system != null and system.sound != null and Vector2(at.x, at.z).distance_to(Vector2(_player_pos().x, _player_pos().z)) < 40.0 and _scatter_wait <= 0.0:
		_scatter_wait = 1.5
		system.sound.play_at("wings", at + Vector3(0, 1, 0), -4.0, _rng.randf_range(0.92, 1.08))


func _on_shot(d: Dictionary) -> void:
	if typeof(d.get("pos")) == TYPE_VECTOR3:               # andere Teile des Spiels senden die Ereignisse; was keine Stelle hat, zählt nicht
		scatter_all(d["pos"], 45.0)


func _on_crime(d: Dictionary) -> void:
	var sev: Variant = d.get("severity", 0)
	if typeof(d.get("pos")) == TYPE_VECTOR3 and (typeof(sev) == TYPE_INT or typeof(sev) == TYPE_FLOAT) and float(sev) >= 20.0:
		scatter_all(d["pos"], 30.0)


## Schreck durch den Spieler oder Fahrzeuge (alle 0,2 s).
func _scare_scan(delta: float) -> void:
	_scan -= delta
	if _scan > 0.0:
		return
	var dt := 0.2 - _scan
	_scan = 0.2
	var pp := _player_pos()
	_player_speed = Vector2(pp.x - _player_prev.x, pp.z - _player_prev.z).length() / maxf(dt, 0.05)
	_player_prev = pp
	var mode: String = game.call("player_mode") if game.has_method("player_mode") else ""
	var range_player := B.PIGEON_SCATTER_PLAYER
	if mode == "":
		range_player = B.PIGEON_SCATTER_RUN if _player_speed > 4.5 else B.PIGEON_SCATTER_PLAYER
	elif _player_speed > B.PIGEON_SCATTER_SPEED:
		range_player = B.PIGEON_SCATTER_VEHICLE
	var vehicles := get_tree().get_nodes_in_group("traffic_vehicles")
	for b: Bird in birds:
		if b.mode != Mode.GROUND:
			continue
		var d_player := Vector2(b.pos.x - pp.x, b.pos.z - pp.z).length()
		if d_player < range_player:
			scatter(b, pp)
			_wing_sound(b.pos)
			continue
		for v in vehicles:
			var vn := v as Node3D
			if vn == null:
				continue
			var vspeed: Variant = vn.get("speed")       # ein Fahrzeug ohne Feld `speed` zählt als stehend (float(null) wäre ein Fehler)
			if typeof(vspeed) != TYPE_FLOAT and typeof(vspeed) != TYPE_INT:
				continue
			var vd := Vector2(b.pos.x - vn.global_position.x, b.pos.z - vn.global_position.z).length()
			if vd < B.PIGEON_SCATTER_VEHICLE and float(vspeed) > B.PIGEON_SCATTER_SPEED:
				scatter(b, vn.global_position)
				_wing_sound(b.pos)
				break
	# Aufgescheuchte Nachbarn fliegen mit: ein Vogel in der Luft nahe am Boden stört die Nachbarn
	for b: Bird in birds:
		if b.mode != Mode.FLY:
			continue
		for c: Bird in birds:
			if c.mode == Mode.GROUND and not c.crow == b.crow and Vector2(c.pos.x - b.pos.x, c.pos.z - b.pos.z).length() < 2.5 and b.pos.y < 3.0:
				scatter(c, b.pos)


# ------------------------------------------------------------------------------------------------ Takt

func _process(delta: float) -> void:
	if game == null or not game.game_ready:
		return
	delta = minf(delta, 0.1)
	_scatter_wait = maxf(0.0, _scatter_wait - delta)
	_hour_cache = GameState.hour
	var rain: float = float(system.rain_amount()) if system != null and system.has_method("rain_amount") else 0.0
	if rain >= B.PIGEON_RAIN_LEAVE:
		_rain_gone = true
	elif rain < B.PIGEON_RAIN_RETURN:
		_rain_gone = false
	_update_presence(_hour_cache)
	var pp := _player_pos()
	# Der Schwarm bleibt am nächsten Ort zum Spieler, wechselt aber ab und zu die Futterstelle
	_relocate -= delta
	if _relocate <= 0.0:
		_relocate = B.PIGEON_HOME_RELOCATE * _rng.randf_range(0.8, 1.3)
		var best := 0
		var best_d := 1.0e9
		for i in homes.size():
			var d := Vector2(homes[i].x - pp.x, homes[i].z - pp.z).length()
			d += _rng.randf_range(0.0, 35.0)          # nicht immer der nächste
			if d < best_d and i != active_home:
				best_d = d
				best = i
		active_home = best
	var near := Vector2(homes[active_home].x - pp.x, homes[active_home].z - pp.z).length() < B.PIGEON_ACTIVE_RANGE
	enabled_now = near
	_scare_scan(delta)
	_retire_flyers(delta)
	var centroid := Vector3.ZERO
	var flying := 0
	for b: Bird in birds:
		if b.mode == Mode.FLY:
			centroid += b.pos
			flying += 1
	if flying > 0:
		centroid /= float(flying)
	var shown := 0
	for b: Bird in birds:
		if b.mode == Mode.GONE:
			continue
		match b.mode:
			Mode.GROUND:
				_tick_ground(b, delta, pp)
			Mode.FLY:
				_tick_fly(b, delta, centroid, flying)
			Mode.LAND:
				_tick_land(b, delta)
		if near:
			_write(b, shown)
			shown += 1
	_set_visible(shown if near else 0)


func _set_visible(n: int) -> void:
	_body.multimesh.visible_instance_count = n
	_wing_l.multimesh.visible_instance_count = n
	_wing_r.multimesh.visible_instance_count = n


func _tick_ground(b: Bird, delta: float, pp: Vector3) -> void:
	b.timer -= delta
	b.peck = maxf(0.0, b.peck - delta * 2.2)
	b.coo_timer -= delta
	var home: Vector3 = homes[b.home]
	if b.timer <= 0.0:
		b.timer = _rng.randf_range(0.8, 3.2)
		var roll := _rng.randf()
		if roll < 0.4:
			b.walk_dir = Vector2.ZERO
			b.peck = 1.0
		elif roll < 0.9:
			var a := _rng.randf() * TAU
			b.walk_dir = Vector2(cos(a), sin(a))
		else:
			b.walk_dir = Vector2.ZERO
		# zu weit von der Futterstelle weg: zurück
		if Vector2(b.pos.x - home.x, b.pos.z - home.z).length() > B.PIGEON_HOME_RADIUS and not b.crow:
			var back := Vector2(home.x - b.pos.x, home.z - b.pos.z).normalized()
			b.walk_dir = back
	if b.walk_dir.length() > 0.1:
		var sp := B.PIGEON_WALK_SPEED * (1.0 if not b.crow else 0.8)
		b.pos.x += b.walk_dir.x * sp * delta
		b.pos.z += b.walk_dir.y * sp * delta
		b.heading = lerp_angle(b.heading, atan2(b.walk_dir.x, b.walk_dir.y), minf(1.0, delta * 6.0))
		b.flap += delta * 9.0
	# gurren (Tauben) und krächzen (Krähen), nur wenn der Spieler nah genug ist, um es zu hören
	if b.coo_timer <= 0.0:
		b.coo_timer = _rng.randf_range(B.PIGEON_COO_EVERY[0], B.PIGEON_COO_EVERY[1]) * (2.5 if b.crow else 1.0)
		if system != null and system.sound != null and Vector2(b.pos.x - pp.x, b.pos.z - pp.z).length() < 30.0:
			if b.crow:
				system.sound.play_at("caw_%d" % (_rng.randi() % 2), b.pos + Vector3(0, 0.3, 0), -2.0, _rng.randf_range(0.9, 1.1))
				stats["caws"] += 1
			else:
				system.sound.play_at("coo_%d" % (_rng.randi() % 2), b.pos + Vector3(0, 0.2, 0), -9.0, _rng.randf_range(0.9, 1.15), 22.0)
				stats["coos"] += 1


func _tick_fly(b: Bird, delta: float, centroid: Vector3, flying: int) -> void:
	b.timer -= delta
	b.flap += delta * 24.0
	var home: Vector3 = homes[b.home]
	var steer := Vector3.ZERO
	# Höhe halten
	steer.y = clampf((b.height - b.pos.y) * 1.5, -3.0, 4.0)
	# Zusammenhalt
	if flying > 1:
		var to_c := centroid - b.pos
		to_c.y = 0.0
		steer += to_c.normalized() * minf(to_c.length() * 0.12, 1.5)
	# Abstand zu Nachbarn
	for c: Bird in birds:
		if c != b and c.mode == Mode.FLY:
			var dv := b.pos - c.pos
			var dl := dv.length()
			if dl < 1.2 and dl > 0.01:
				steer += dv / dl * (1.2 - dl) * 2.5
	# nicht zu weit vom Platz wegfliegen
	var to_home := Vector3(home.x - b.pos.x, 0.0, home.z - b.pos.z)
	if to_home.length() > 24.0:
		steer += to_home.normalized() * 3.0
	b.vel += steer * delta
	var horiz := Vector2(b.vel.x, b.vel.z)
	if horiz.length() > B.PIGEON_FLY_SPEED:
		horiz = horiz.normalized() * B.PIGEON_FLY_SPEED
		b.vel.x = horiz.x
		b.vel.z = horiz.y
	if horiz.length() < B.PIGEON_FLY_SPEED * 0.6:
		b.vel.x += cos(b.heading) * 2.0 * delta
		b.vel.z += sin(b.heading) * 2.0 * delta
	b.vel.y = clampf(b.vel.y, -4.0, 5.0)
	b.pos += b.vel * delta
	if Vector2(b.vel.x, b.vel.z).length() > 0.5:
		b.heading = lerp_angle(b.heading, atan2(b.vel.x, b.vel.z), minf(1.0, delta * 5.0))
	# Landeanflug
	if b.timer <= 0.0 and not _must_leave(b):
		b.mode = Mode.LAND
		# Ziel: die Futterstelle, oder bei jedem dritten Anflug die gerade aktive
		b.home = active_home if _rng.randf() < 0.7 else b.home
		b.target = _random_near(homes[b.home], B.PIGEON_HOME_RADIUS * 0.8)
		b.timer = 0.0


func _tick_land(b: Bird, delta: float) -> void:
	b.flap += delta * 20.0
	var to := b.target - b.pos
	var flat := Vector2(to.x, to.z)
	var dist := flat.length()
	var sp := clampf(dist * 0.9, 1.2, B.PIGEON_FLY_SPEED * 0.7)
	if dist > 0.3:
		var dir := flat.normalized()
		b.vel.x = dir.x * sp
		b.vel.z = dir.y * sp
		b.heading = lerp_angle(b.heading, atan2(dir.x, dir.y), minf(1.0, delta * 6.0))
	# sinken: höher als der Boden + Abstand aus dem Flachabstand (sanfter Gleitflug)
	var want_y := b.target.y + clampf(dist * 0.55, 0.0, 8.0)
	b.vel.y = clampf((want_y - b.pos.y) * 2.0, -4.5, 3.0)
	b.pos += b.vel * delta
	if dist < 0.5 and b.pos.y - b.target.y < 0.12:
		b.pos.y = b.target.y
		b.mode = Mode.GROUND
		b.timer = _rng.randf_range(0.5, 2.0)
		b.vel = Vector3.ZERO
		stats["landings"] += 1


## Schreibt den Vogel in die drei MultiMeshes (Index `i`).
func _write(b: Bird, i: int) -> void:
	var scale_f := 1.0 if not b.crow else 1.55
	var airborne := b.mode != Mode.GROUND
	var pitch := 0.0
	var y_off := 0.0
	if b.mode == Mode.GROUND:
		pitch = b.peck * 0.75
		if b.walk_dir.length() > 0.1:
			y_off = absf(sin(b.flap)) * 0.012
			pitch += sin(b.flap * 2.0) * 0.08
		y_off += B.PIGEON_SIZE * 0.2 * scale_f
	else:
		pitch = clampf(-b.vel.y * 0.08, -0.5, 0.5)
	var bas := Basis(Vector3.UP, b.heading) * Basis(Vector3.RIGHT, -pitch)
	bas = bas.scaled(Vector3(scale_f, scale_f, scale_f))
	var xf := Transform3D(bas, b.pos + Vector3(0, y_off, 0))
	_body.multimesh.set_instance_transform(i, xf)
	_body.multimesh.set_instance_color(i, b.tint)
	var angle := 0.15
	if airborne:
		angle = sin(b.flap) * 0.9
		if b.mode == Mode.FLY and b.vel.y < -0.5:
			angle = 0.5 + sin(b.flap) * 0.15            # Gleitflug
	var root := Vector3(0.04, 0.06, 0.02) * B.PIGEON_SIZE
	var wr_xf := xf * Transform3D(Basis(Vector3(0, 0, 1), angle), root)
	var wl_xf := xf * Transform3D(Basis(Vector3(0, 0, 1), -angle), Vector3(-root.x, root.y, root.z))
	_wing_r.multimesh.set_instance_transform(i, wr_xf)
	_wing_r.multimesh.set_instance_color(i, b.tint)
	_wing_l.multimesh.set_instance_transform(i, wl_xf)
	_wing_l.multimesh.set_instance_color(i, b.tint)


# ------------------------------------------------------------------------------------------------ Abfragen

func count_mode(mode: int, crow := false) -> int:
	var n := 0
	for b: Bird in birds:
		if b.mode == mode and b.crow == crow:
			n += 1
	return n


func visible_count() -> int:
	return _body.multimesh.visible_instance_count


## Testmenü.
func collect(d: Dictionary) -> void:
	d["add"].call("Leben", "Tauben auffliegen lassen", func() -> String:
		var n := scatter_all(_player_pos(), 200.0)
		return "%d Tauben fliegen auf" % n)
	d["place"].call("Zu den Tauben", (homes[active_home] as Vector3) + Vector3(3.0, 0.3, 0.0))
