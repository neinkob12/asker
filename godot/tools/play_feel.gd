extends SceneTree
## Spielt das Spiel mit echten Eingaben (Tasten, Blickrichtung) und schreibt mit, was ein Spieler dabei erlebt (Auftrag 56, Strang `gefuehl`):
##   godot --headless --path godot --fixed-fps 60 --script res://tools/play_feel.gd -- --weg=anfang|streunen|aerger [--sekunden=240]
## Mit Grafik (xvfb und Vulkan) und `--bild=/abs/ordner` entstehen an den Stationen Bilder. Ausgabe je Station: Leute in 20 m, hörbare Klänge
## in 25 m, Hinweise, Ereignisse; am Ende die stillen und leeren Strecken. Kein Test, sondern die Grundlage der Mängelliste
## (docs/auftraege/56-gefuehl.md).

var main: Node
var pl: Node
var opts := {}
var t := 0.0
var events := {}
var log_t := 0.0
var samples: Array = []
var toasts: Array = []
var shot_n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.save_path = "user://play_feel.json"
	gs.autosave_enabled = false
	gs.delete_save()
	root.get_node("Events").fired.connect(_on_event)
	gs.toast.connect(func(text: String, _k: String) -> void: note("Mitteilung: " + text))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.args = {"new": "1", "home": "1" if opts.get("weg", "anfang") == "anfang" else "0"}
	for k in ["hour", "systems", "weather", "feel"]:
		if opts.has(k):
			main.args[k] = opts[k]
	root.add_child(main)
	while not main.game_ready:
		await process_frame
	pl = main.player
	for i in 260:
		await step()
	match String(opts.get("weg", "anfang")):
		"anfang":
			await way_start()
		"streunen":
			await way_stroll()
		"aerger":
			await way_trouble()
	report()
	quit()


func note(text: String) -> void:
	toasts.append(text)
	print("  %6.1f s  %s" % [t, text])


func _on_event(ev: StringName, d: Dictionary) -> void:
	if ev in [&"marker_add", &"marker_remove", &"weather_changed", &"wanted_level", &"tram_arrived", &"tram_departed"]:
		return
	events[ev] = int(events.get(ev, 0)) + 1
	if int(events[ev]) <= 3:
		print("  %6.1f s  [%s] %s" % [t, ev, str(d).left(110)])


func step() -> void:
	await physics_frame
	t += 1.0 / 60.0
	log_t -= 1.0 / 60.0
	if log_t <= 0.0:
		log_t = 1.0
		sample()


func sample() -> void:
	var p: Vector3 = main.player_pos()
	var near := 0
	for n in get_nodes_in_group("pedestrians"):
		if is_instance_valid(n) and (n as Node3D).global_position.distance_to(p) < 20.0:
			near += 1
	samples.append([t, p, near, heard(p).size(), String(pl.focus)])


func heard(p: Vector3) -> Array:
	var out: Array = []
	for n in root.find_children("*", "AudioStreamPlayer3D", true, false):
		var a := n as AudioStreamPlayer3D
		if a.playing and a.global_position.distance_to(p) < 25.0:
			out.append(a.name)
	return out


func key(code: Key, frames := 3) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		for i in frames:
			await step()


func look_at(p: Vector3) -> void:
	var from: Vector3 = pl.global_position + Vector3(0, 1.68, 0)
	var to := p - from
	pl.rotation.y = atan2(-to.x, -to.z)
	pl.pitch = atan2(to.y, Vector2(to.x, to.z).length())


## Läuft den Straßen entlang zu einem Punkt, mit Vorwärtstaste; klemmt er, springt er und geht seitlich.
func travel(to: Vector3, reach := 2.5, limit := 120.0, run := true) -> bool:
	var net: Object = main.systems["game"].nav.net
	var here: Vector3 = main.player_pos()
	var line: PackedVector2Array = net.route(Vector2(here.x, here.z), Vector2(to.x, to.z))
	line.append(Vector2(to.x, to.z))
	return await follow(line, reach, limit, run)


func follow(line: PackedVector2Array, reach := 1.2, limit := 60.0, run := true) -> bool:
	Input.action_press("move_forward")
	if run:
		Input.action_press("sprint")
	var i := 0
	var start := t
	var last: Vector3 = pl.global_position
	var stuck := 0.0
	while t - start < limit and i < line.size():
		var p: Vector3 = pl.global_position
		var d := line[i] - Vector2(p.x, p.z)
		if d.length() < (reach if i == line.size() - 1 or reach < 1.0 else 2.0):
			i += 1
			continue
		pl.rotation.y = atan2(-d.x, -d.y)
		await step()
		if pl.global_position.distance_to(last) < 0.02:
			stuck += 1.0 / 60.0
		else:
			stuck = maxf(0.0, stuck - 0.05)
		last = pl.global_position
		if stuck > 0.8:
			stuck = 0.0
			print("  %6.1f s  KLEMMT bei %s auf dem Weg nach %s" % [t, pl.global_position.snappedf(0.1), line[i]])
			Input.action_press("move_left" if int(t) % 2 == 0 else "move_right")
			await key(KEY_SPACE)
			for k in 40:
				await step()
			Input.action_release("move_left")
			Input.action_release("move_right")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	print("  %6.1f s  %s bei %s" % [t, "angekommen" if i >= line.size() else "NICHT angekommen", pl.global_position.snappedf(0.1)])
	return i >= line.size()


func use(p: Vector3) -> String:
	look_at(p)
	for i in 6:
		await step()
	var hint := String(pl.focus)
	print("  %6.1f s  Hinweis: „%s“" % [t, hint])
	if hint != "":
		await key(KEY_E)
	return hint


func shot(label: String) -> void:
	var p: Vector3 = main.player_pos()
	print("STATION %s  %s  %s  Leute %d  Klänge %s" % [label, main.day_night.clock_text(), p.snappedf(0.1), samples[-1][2], heard(p)])
	if not opts.has("bild"):
		return
	for i in 12:
		await process_frame
	DirAccess.make_dir_recursive_absolute(String(opts["bild"]))
	root.get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [opts["bild"], shot_n, label])
	shot_n += 1


func hold(sec: float) -> void:
	var a := t
	while t - a < sec:
		await step()


## 1. Aufwachen, Wohnung, Hof, Büdchen, Hein, erster Kunde.
func way_start() -> void:
	var home: Node = main.systems["home"]
	await shot("aufwachen")
	for q in [["bett", home.spot_pos("bed")]]:
		await use(q[1])
		await key(KEY_ESCAPE)
	var w := func(x: float, z: float) -> Vector2:
		var v: Vector3 = home.to_world(Vector3(x, 0, z))
		return Vector2(v.x, v.z)
	var gx := float(home.home["gate_x"])
	await follow(PackedVector2Array([w.call(5.6, -3.6), w.call(5.0, -3.75), w.call(3.4, -3.7)]), 0.4, 15.0, false)
	await use(home.to_world(Vector3(2.33, 1.2, -3.67)))
	await hold(1.2)
	await follow(PackedVector2Array([w.call(1.75, -3.7), w.call(1.65, -1.0)]), 0.35, 15.0, false)
	await use(home.to_world(Vector3(1.62, 1.2, -0.1)))
	await hold(1.2)
	await follow(PackedVector2Array([w.call(1.62, 1.4)]), 0.4, 15.0, false)
	await shot("hof")
	await follow(PackedVector2Array([w.call(-1.0, 2.6), w.call(gx + 1.3, 2.6)]), 0.5, 25.0, false)
	await use(home.to_world(Vector3(gx, 1.2, 2.6)))
	await hold(1.5)
	await follow(PackedVector2Array([w.call(gx - 2.0, 2.6)]), 0.5, 15.0, false)
	await shot("strasse")
	await travel(main.respawn_point, 2.0, 150.0)
	await shot("buedchen")
	await use(main.hein.global_position + Vector3(0, 1.3, 0))
	await hold(0.5)
	await key(KEY_ESCAPE)
	if not main.customers.active.is_empty():
		var c: Node3D = main.customers.active[0]
		await travel(c.global_position, 1.8, 60.0)
		await use(c.global_position + Vector3(0, 1.3, 0))
		await shot("kunde")
		await key(KEY_ESCAPE)


const STROLL := [[-4.0, 31.0], [-7.0, 23.0], [21.0, 8.0], [40.0, 60.0], [8.0, 58.0], [-26.0, 50.0], [-60.0, 60.0], [-20.0, -90.0], [-10.0, -170.0],
		[90.0, 60.0], [150.0, 30.0]]


## 2. Nur herumstreunen: elf Punkte zwischen Platz, Severinstraße, Ring und Bonner Straße.
func way_stroll() -> void:
	var limit := float(opts.get("sekunden", "260"))
	for i in STROLL.size():
		var s: Array = STROLL[i]
		if t > limit:
			break
		await travel(Vector3(s[0], 0, s[1]), 4.0, 70.0, i % 2 == 0)
		await hold(2.0)
		await shot("weg%d" % i)


## 3. Ärger: Schlägerei, gezogene Waffe, Autoklau.
func way_trouble() -> void:
	await travel(Vector3(0, 0, 40), 4.0, 40.0)
	var peds: Array = get_nodes_in_group("pedestrians").filter(func(n): return n.get("role") == "civil")
	peds.sort_custom(func(a, b): return a.global_position.distance_to(pl.global_position) < b.global_position.distance_to(pl.global_position))
	if not peds.is_empty():
		var v: Node3D = peds[0]
		for i in 5:
			pl.global_position = v.global_position + Vector3(0, 0.1, 1.2)
			look_at(v.global_position + Vector3(0, 1.4, 0))
			pl.punch_now()
			await hold(0.8)
	await shot("schlaegerei")
	await hold(6.0)
	main.systems["crime"].armory.call("give", "pistol") if main.systems["crime"].armory.has_method("give") else null
	await key(KEY_Q)
	await hold(4.0)
	await shot("waffe")
	await hold(12.0)
	await shot("danach")
	await hold(float(opts.get("sekunden", "60")))


func report() -> void:
	print("--- Ereignisse: ", events)
	var empty := 0
	var silent := 0
	var talk := {}
	for s in samples:
		empty += int(s[2] == 0)
		silent += int(s[3] == 0)
		if s[4] != "":
			talk[s[4]] = int(talk.get(s[4], 0)) + 1
	print("--- %d s gespielt, niemand in 20 m: %d s, kein Klang in 25 m: %d s, Mitteilungen: %d" % [samples.size(), empty, silent, toasts.size()])
	print("--- Hinweise unterwegs: ", talk)
