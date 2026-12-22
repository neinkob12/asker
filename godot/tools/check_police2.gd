extends SceneTree
## Prüft Auftrag 55, Strang `police2`: Lichtbalken und Sirene am Einsatzfahrzeug (Lage aus den Eckpunkten des Modells, nicht
## geraten), Blitzmuster, Sirene (3D, Reichweite, Wrack ist still) und die schärfere Polizei (Streifen je Stern, Weste, Trefferchance).
## Nur Zahlen, ohne Bild, endet mit quit().
##   godot --headless --path godot --script tools/check_police2.gd

var failures := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK     ", what)
	else:
		failures += 1
		print("  FEHLER ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	print("== Lichtbalken je Modell")
	for entry in ["police", "police:mannschaftswagen", "ambulance", "fire"]:
		var kind: String = entry.get_slice(":", 0)
		var model := String(load("res://scripts/life/traffic/traffic_balance.gd").EM_MODEL[kind]) if entry.get_slice_count(":") == 1 else String(entry.get_slice(":", 1))
		var roof := TrafficEmergency.roof_of(model)
		var dims: Array = load("res://scripts/life/traffic/traffic_balance.gd").DIMS[model]
		var v := TrafficVeh.new()
		v.kind = kind
		v.model = model
		v.hl = float(dims[0])
		v.hw = float(dims[1])
		v.siren = true
		var em := TrafficEmergency.new()
		get_root().add_child(em)
		em.setup(v)
		var top: float = roof["top"]
		var lamps := 0
		var in_roof := true
		for l in em._lamps_a + em._lamps_b:
			lamps += 1
			var p: Vector3 = l.position
			if p.y < top - 0.3:
				continue                     # Frontblitzer im Grill: eigener Test unten
			if p.y < top - 0.05 or p.y > top + 0.3 or absf(p.x) > v.hw * 1.3:
				in_roof = false
			if p.z < float(roof["roof_z0"]) - 0.2 or p.z > float(roof["roof_z1"]) + 0.2:
				in_roof = false
		ok(lamps >= 2 and in_roof, "%s (%s): Lampen sitzen über der Dachfläche (Dach %.2f m, z %.2f bis %.2f)" % [kind, model, top, roof["roof_z0"], roof["roof_z1"]])
		ok(em._bar_pos.y >= top - 0.01 and em._bar_pos.y <= top + 0.12, "%s: Balken steht auf dem Dach" % kind)
		if kind != "fire":
			var front_ok := false
			for l in em._lamps_a + em._lamps_b:
				var q: Vector3 = l.position
				if q.y < top - 0.3 and absf(q.z - float(roof["front_z"])) < 0.3 and q.y < float(roof["front_h"]):
					front_ok = true
			ok(front_ok, "%s: Frontblitzer sitzt vorn unterhalb der Haubenkante" % kind)
		ok(TrafficEmergency.SIREN_CUTOFF_CABIN < TrafficEmergency.SIREN_CUTOFF_OPEN and TrafficEmergency.SIREN_DB_CABIN < TrafficEmergency.SIREN_DB, "im Spielerauto leiser und dumpfer")
		# Blitzmuster: tick bis Schritt 0 (links an), später Schritt 4 (rechts an)
		v.state = "drive"
		em.tick(0.01)
		ok(em._siren_on, "%s: Blaulicht geht mit dem Einsatz an" % kind)
		var a_on: bool = em._lamps_a[0].material_override != em._mat_off
		var b_on: bool = em._lamps_b[0].material_override != em._mat_off
		ok(a_on and not b_on, "%s: erster Schritt leuchtet nur links" % kind)
		for i in 4:
			em.tick(0.1)
		a_on = em._lamps_a[0].material_override != em._mat_off
		b_on = em._lamps_b[0].material_override != em._mat_off
		ok(a_on != b_on or (not a_on and not b_on), "%s: nie beide Seiten zugleich" % kind)
		v.state = "wreck"
		v.hazard = true
		em.tick(0.1)
		ok(not em._siren_on and em._light.light_energy == 0.0, "%s: ein Wrack ist still und dunkel" % kind)
		em.queue_free()
	print("== Sirenenklang")
	var sir := TrafficSirens.new()
	get_root().add_child(sir)
	sir.setup(null)
	ok(sir.voices.size() == 3, "drei Stimmen für alle Wagen")
	for q in sir.voices:
		var pl: AudioStreamPlayer3D = q["player"]
		ok(pl.max_distance >= 120.0 and pl.max_distance <= 200.0 and pl.doppler_tracking == AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED, "3D, trägt %.0f m, ohne Doppler (sonst liefe der Takt auseinander)" % pl.max_distance)
	sir.queue_free()
	var st := TrafficEmergency.siren_stream()
	ok(absf(st.get_length() - TrafficEmergency.SIREN_SECONDS) < 0.05 and st.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Sirene ist eine Schleife von %.1f s" % st.get_length())

	print("== Polizei stärker")
	var WB = load("res://scripts/wanted/wanted_balance.gd")
	ok(int(WB.CARS_BY_LEVEL[2]) >= 1 and int(WB.CARS_BY_LEVEL[3]) >= 3 and int(WB.CARS_BY_LEVEL[5]) >= 5, "Streifenwagen je Stern %s" % [WB.CARS_BY_LEVEL])
	var mono := true
	for i in range(1, 6):
		if int(WB.CARS_BY_LEVEL[i]) < int(WB.CARS_BY_LEVEL[i - 1]) or int(WB.BLOCKS_BY_LEVEL[i]) < int(WB.BLOCKS_BY_LEVEL[i - 1]):
			mono = false
	ok(mono and int(WB.CARS_MAX) >= int(WB.CARS_BY_LEVEL[5]), "Wagen und Sperren steigen mit der Stufe, CARS_MAX reicht")
	ok(int(WB.BLOCKS_BY_LEVEL[3]) >= 1 and int(WB.BLOCKS_BY_LEVEL[5]) >= 4, "Straßensperren ab Stufe 3 (%s)" % [WB.BLOCKS_BY_LEVEL])
	ok(float(WB.CAR_INTERVAL) <= 4.0 and float(WB.FIRST_CAR_DELAY) <= 2.5, "Verstärkung kommt in Wellen schnell (%.1f s, erste nach %.1f s)" % [WB.CAR_INTERVAL, WB.FIRST_CAR_DELAY])
	ok(int(WB.OFFICERS_MAX) >= 12 and int(WB.OFFICERS_PER_CAR) >= 3, "mehr Beamte (%d je Wagen, höchstens %d)" % [WB.OFFICERS_PER_CAR, WB.OFFICERS_MAX])
	ok(float(WB.SURROUND_RADIUS) > 10.0 and int(WB.SURROUND_FROM_LEVEL) <= 3, "Wagen umzingeln ab Stufe %d" % WB.SURROUND_FROM_LEVEL)
	ok(int(WB.HOSTILE_AT_LEVEL) <= 4, "Beamte schießen schon ab Stufe %d ohne Warnung" % WB.HOSTILE_AT_LEVEL)
	ok(float(WB.DECAY[3]) <= 0.6, "Fahndung klingt langsamer ab (Stufe 3: %.2f/s)" % WB.DECAY[3])
	ok(CrimeBalance.OFFICER_HEALTH_FACTOR >= 1.5, "Schutzweste: Beamte halten %.1f-mal so viel aus" % CrimeBalance.OFFICER_HEALTH_FACTOR)
	ok(CrimeBalance.COP_HIT_NEAR >= 0.7 and CrimeBalance.COP_HIT_FAR >= 0.15 and CrimeBalance.COP_FIRE_INTERVAL <= 0.9, "Beamte zielen und schießen besser")
	# Die Weste steht im Code des Beamten (ein echter Beamter braucht die ganze Spielwelt, siehe check_wanted)
	var src := FileAccess.get_file_as_string("res://scripts/patrol.gd")
	ok(src.count("OFFICER_HEALTH_FACTOR") >= 2, "Beamte (neu und nach dem Zurücksetzen) bekommen die Weste")
	print("== Strang police3: Rammen, Deckung, Funkruf")
	ok(WB.RAM_ENABLED and int(WB.RAM_FROM_LEVEL) == 3 and float(WB.RAM_COOLDOWN) >= 4.0, "Rammen ab Stufe %d mit Abklingzeit %.1f s" % [WB.RAM_FROM_LEVEL, WB.RAM_COOLDOWN])
	ok(float(WB.RAM_IMPULSE) > 0.0 and float(WB.RAM_IMPULSE) <= 8.0 and float(WB.RAM_IMPACT) > float(Balance.CAR_DAMAGE_MIN_SPEED), "Schubs klein (%.1f m/s), Aufprall %.1f m/s macht Schaden" % [WB.RAM_IMPULSE, WB.RAM_IMPACT])
	ok(WB.COVER_ENABLED and float(WB.COVER_RAIL_CLEAR) >= 2.0 and float(WB.COVER_HOLD) > 0.0, "Deckung mit Abstand zu Gleisen (%.1f m)" % WB.COVER_RAIL_CLEAR)
	ok(WB.RADIO_ENABLED and float(WB.RADIO_DELAY) < float(WB.CAR_INTERVAL) and int(WB.RADIO_EXTRA_CARS) >= 1, "Funkruf: Welle nach %.1f s statt %.1f s" % [WB.RADIO_DELAY, WB.CAR_INTERVAL])
	var ws: Node = load("res://scripts/wanted/wanted_system.gd").new()
	ws.last_known = Vector3(0, 0, 0)
	var cv := TrafficVeh.new()
	cv.kind = "police"
	cv.pos = Vector2(20.0, 0.0)
	cv.dir = Vector2.RIGHT
	cv.hl = 2.4
	cv.hw = 0.95
	var cp: Vector3 = ws.cover_point(Vector3(20, 0, 0), cv)
	ok(cp != Vector3.INF and cp.x > cv.pos.x + cv.hl, "Deckungspunkt liegt hinter dem Wagen, von der Fahndungsstelle aus gesehen (x=%.1f)" % cp.x)
	ws.free()
	print("\n%d Prüfungen, %d Fehler" % [checks, failures])
	quit(1 if failures > 0 else 0)
