extends Node
## System "figures" (Auftrag 55, Strang figures): hält die Figuren (Personen) mit dem Rest der Welt im Gleichschritt.
## Beschreibung: docs/figuren.md. Das System kennt nur den Kern (`game.day_night`, `game.peds`, `game.player`) und die Ereignisse.
##
## Was es tut:
##  - Nacht und Nässe gehen an die Shader aller Figuren (`PersonModel.set_environment`): Gesichter und Kleidung hellen bei Nacht
##    leicht auf, bei Nässe (Ereignis `weather_changed` mit `wet`, oder `rain_changed`) werden Stoff und Haut dunkler und glänzender.
##  - Schüsse (`weapon_fired`) lassen Figuren in Hörweite zusammenzucken (`PersonLife.startle_now`), kurz bevor `Panic` sie rennen lässt.
##  - Regen für die Schirme der Figuren: Ereignis `rain_changed {on}` (oder Testmenü). Das Wetter-System macht eigene Schirme;
##    wer meine nutzen will, sendet `rain_changed` (siehe docs/figuren.md).
##  - Testmenü (Ereignis `cheats_collect`, Gruppe "Figuren"): Galerie von zwanzig Leuten, Verkäufer/Fahrer/Arbeiter/Polizist
##    vor die Nase stellen, Regen, Galerie wegräumen.
## Jedes Teil ist über `FiguresBalance` einzeln abschaltbar; ohne dieses System laufen die Figuren unverändert weiter.

var game: Node
var rain := false
var wet_weather := 0.0                 # Nässe aus dem Wetter-System (Ereignis weather_changed)
var spawned: Array = []                # Pedestrian-Knoten der Galerie (Testmenü)
var startled_total := 0                # wie viele Figuren seit dem Start zusammengezuckt sind (Prüfskripte)
var gallery_count := 0
var _last_night := -1.0


func setup(g: Node) -> void:
	game = g
	name = "System_figures"
	if not FiguresBalance.ENABLED:
		return
	if game.day_night != null:
		if not game.day_night.night_changed.is_connected(_on_night):
			game.day_night.night_changed.connect(_on_night)
		_apply_environment(float(game.day_night.night))
	Events.on("weapon_fired", _on_fired)
	Events.on("rain_changed", _on_rain)
	Events.on("weather_changed", _on_weather)
	Events.on("cheats_collect", _on_cheats)
	if not GameState.new_game_started.is_connected(_on_new_game):
		GameState.new_game_started.connect(_on_new_game)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_fired)
	Events.off("rain_changed", _on_rain)
	Events.off("weather_changed", _on_weather)
	Events.off("cheats_collect", _on_cheats)
	if GameState.new_game_started.is_connected(_on_new_game):
		GameState.new_game_started.disconnect(_on_new_game)
	clear_gallery()
	PersonLife.set_rain(false)
	PersonModel.set_environment(0.0, 0.0)


## Neues Spiel (F9): Die Galerie aus dem Testmenü gehört nicht in den neuen Spielstand, der Regen für Figuren auch nicht.
func _on_new_game() -> void:
	clear_gallery()
	if rain:
		set_rain(false)


# --- Nacht, Nässe, Regen ---------------------------------------------------------------------------------------------------

func _on_night(amount: float) -> void:
	# Nur weitergeben, wenn sich etwas Sichtbares geändert hat (der Tageslauf meldet jedes Bild)
	if absf(amount - _last_night) < 0.01:
		return
	_apply_environment(amount)


func _apply_environment(night: float) -> void:
	_last_night = night
	var wet := maxf(wet_weather, FiguresBalance.WET_AT_NIGHT * night if FiguresBalance.WET_NIGHT_ENABLED else 0.0)
	if rain:
		wet = 1.0
	PersonModel.set_environment(night, wet)


func _on_rain(d: Dictionary) -> void:
	set_rain(bool(d.get("on", false)))


func set_rain(on: bool) -> void:
	rain = on
	PersonLife.set_rain(on)
	_apply_environment(maxf(_last_night, 0.0))


func _on_weather(d: Dictionary) -> void:
	var w := clampf(float(d.get("wet", 0.0)), 0.0, 1.0)
	if absf(w - wet_weather) < 0.02:
		return
	wet_weather = w
	_apply_environment(maxf(_last_night, 0.0))


# --- Schüsse ---------------------------------------------------------------------------------------------------------------

func _on_fired(d: Dictionary) -> void:
	if not FiguresBalance.ENCOUNTERS_ENABLED:
		return
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	# leise Waffen (kleine Hörweite) lassen nur die Nächsten zusammenzucken, laute höchstens bis STARTLE_RANGE
	var reach := minf(float(d.get("loudness", FiguresBalance.STARTLE_RANGE)), FiguresBalance.STARTLE_RANGE)
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.dead or ped.figure_life == null:
			continue
		if ped.global_position.distance_to(pos) > reach:
			continue
		ped.figure_life.startle_now(pos)
		startled_total += 1


# --- Testmenü --------------------------------------------------------------------------------------------------------------

func _on_cheats(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if not add.is_valid():
		return
	add.call("Figuren", "Zwanzig Leute vor mir", func() -> String:
		var n := spawn_gallery(FiguresBalance.GALLERY_COUNT, ["civil", "customer"])
		return "%d Leute stehen vor dir (Schau sie dir aus der Nähe an)" % n if n > 0 else "Hier ist kein Platz")
	add.call("Figuren", "Verkäufer, Fahrer, Arbeiter, Polizist", func() -> String:
		var n := spawn_gallery(4, ["clerk", "driver", "worker", "officer"])
		return "%d Berufe stehen vor dir" % n if n > 0 else "Hier ist kein Platz")
	add.call("Figuren", "Regen für die Figuren an/aus", func() -> String:
		set_rain(not rain)
		return "Regen für Figuren: %s (nass und Schirme)" % ("an" if rain else "aus"))
	add.call("Figuren", "Galerie wegräumen", func() -> String:
		var n := clear_gallery()
		return "%d Leute weggeräumt" % n)
	add.call("Figuren", "Alle zusammenzucken lassen", func() -> String:
		var n := 0
		for p in get_tree().get_nodes_in_group("pedestrians"):
			var ped := p as Pedestrian
			if ped != null and ped.figure_life != null and not ped.dead:
				ped.figure_life.startle_now()
				n += 1
		return "%d Leute zucken zusammen" % n)


## Stellt Figuren in zwei Reihen vor den Spieler, mit dem Gesicht zu ihm. `outfits` sind Rollen des Aussehens
## (civil, customer, clerk, driver, worker, officer); sie werden der Reihe nach verteilt. Gibt zurück, wie viele es wurden.
func spawn_gallery(count: int, outfits: Array) -> int:
	if game == null or game.player == null or game.peds == null:
		return 0
	spawned = spawned.filter(func(p) -> bool: return is_instance_valid(p))      # wer inzwischen weg ist (erschossen, ersetzt), zählt nicht mehr
	var room := maxi(FiguresBalance.GALLERY_MAX - spawned.size(), 0)
	var n := mini(count, room)
	if n <= 0:
		return 0
	var from: Vector3 = game.player_pos()
	var fwd := Vector3.FORWARD
	var cam = game.player.get("camera")
	if cam != null:
		fwd = -(cam as Node3D).global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var per_row := FiguresBalance.GALLERY_ROW
	for i in n:
		var row := int(i / float(per_row))
		var col := i % per_row
		var rows_here := mini(n - row * per_row, per_row)
		var x := (float(col) - float(rows_here - 1) * 0.5) * FiguresBalance.GALLERY_SPACING
		var pos := from + fwd * (FiguresBalance.GALLERY_DIST + float(row) * 1.5) + side * x + Vector3(0.0, 0.4, 0.0)
		gallery_count += 1
		var outfit: String = String(outfits[i % outfits.size()])
		var ped := Pedestrian.new()
		ped.name = "Galerie%d" % gallery_count
		game.peds.add_child(ped)
		ped.setup(FiguresBalance.GALLERY_SEED + gallery_count * 7, {"outfit": outfit}, "dealer")
		ped.global_position = pos
		ped.stand_still(false)
		ped.watch_player = true
		ped.look_yaw = ped.yaw_to(from)
		ped.rotation.y = ped.look_yaw
		spawned.append(ped)
	return n


func clear_gallery() -> int:
	var n := 0
	for p in spawned:
		if is_instance_valid(p):
			(p as Node).queue_free()
			n += 1
	spawned.clear()
	return n
