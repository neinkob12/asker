extends Node
## System „Fahndung“ (Auftrag 55, Strang `wanted`): Zeugen, Fahndungsstufen 0 bis 5, Streifenwagen mit Sonderrecht,
## Straßensperren, Rettungsdienst und Feuerwehr. `main.gd` lädt es über `SYSTEMS` und ruft `setup(game)`. Alles Weitere
## (Aufbau, Stellwerte, Ereignisse) steht in docs/fahndung.md, alle Zahlen in `wanted_balance.gd`.
##
## Hört auf `crime` (Zeugen suchen, Wert steigt), `carjack_police_called`, `vehicle_burning` (Feuerwehr), `cheats_collect`,
## `shop_entered`/`shop_left` (Verstecken) und die Spielstand-Signale. Kennt andere Systeme nur über `game.systems.get(...)`
## mit Null-Prüfung (`traffic`) und `has_method`/`call`; die Streife (`game.patrol`) gehört zum Kern.
## Sendet `wanted_level {level, old}`, `wanted_reported {pos, kind, ped}`, `wanted_description {...}`, `witness_calling`,
## `emergency_dispatched {kind, pos}`, `emergency_arrived {kind, pos}`, `ped_revived {ped}`.

const B := preload("res://scripts/wanted/wanted_balance.gd")
const RideStop := preload("res://scripts/wanted/ride_stop.gd")
const TeamKit := preload("res://scripts/wanted/team_kit.gd")
const FireTarget := preload("res://scripts/rescue/fire_target.gd")
const RescueB := preload("res://scripts/rescue/rescue_balance.gd")
const SAVE_ID := "wanted"
const DOWNED := [Pedestrian.State.RAGDOLL, Pedestrian.State.KO, Pedestrian.State.STAGGER, Pedestrian.State.GETUP, Pedestrian.State.DEAD]

var game: Node
var enabled := false
var hud: WantedHud
var ride_stop: Node = null                 # Polizei gegen Fahrgast in Bus und Bahn (Auftrag 63)
var heat := 0.0                           # Fahndungswert (0 bis HEAT_MAX); die Stufe ergibt sich aus `STAR_AT`
var level := 0                            # Sterne (0 bis 5)
var stage := 0                            # Lagestufe (0 bis 14, `WantedBalance.STAGES`): bestimmt, wer kommt (Auftrag 65)
var last_known := Vector3.ZERO            # wo der Täter zuletzt gesehen oder gemeldet wurde
var description := {}                     # Täterbeschreibung: {key, on_foot, model, color_name, text}
var witnesses: Array = []                 # laufende Anrufe: {ped, kind, pos, left, desc}
var units: Array = []                     # Einsatzfahrzeuge: {role, veh, state, ...}
var collect_dead: bool = RescueB.ENABLED      # Tote holt ein Wagen ab, wenn der Spieler in der Nähe ist (sonst verschwinden sie nach `EMS_REMOVE_AFTER`)
var incidents: Array = []                 # Verletzte und Brände, die auf Hilfe warten
var recognized := false                   # eine Streife erkennt den Täter gerade
var seen_override := -1                   # Prüfungen: -1 echt, 0 nie gesehen, 1 immer gesehen
var stats := {
	"calls": 0, "calls_aborted": 0, "reports": 0, "cars_sent": 0, "cars_arrived": 0, "blocks": 0, "officers_out": 0,
	"ems_sent": 0, "revived": 0, "covered": 0, "removed": 0, "fires_out": 0, "level_max": 0, "arrests": 0,
	"cops_down": 0, "waves": 0,
}

var _rng := RandomNumberGenerator.new()
var _ems_rng := RandomNumberGenerator.new()
var _clock := 0.0
var _cooldown: Dictionary = {}            # Instanz-ID -> Zeit, bis zu der dieser Passant nicht noch einmal anruft
var _report_times: Array[float] = []
var _in_shop := false
var _foot_key := "foot"                   # Auftrag 56 (`home`): Umziehen ändert die Beschreibung zu Fuß
var _foot_text := "zu Fuß"
var _next_car_at := 0.0
var _next_block_at := 0.0
var _resp_t := 0.0
var _ems_t := 0.0
var _unknown_seen := 0.0
var _serial := 0
var _radio_until := -1.0                  # bis zu dieser Zeit gilt ein Funkruf (Strang police3)
var _wave_left := 0                       # so viele Wagen dürfen in dieser Welle noch losfahren (Auftrag 65)
var _wave_at := -1.0                      # dann fährt der Ersatz für Ausfälle los (-1: niemand fehlt)
var _surplus_at := -1.0
var _case := 0                            # laufende Nummer der Taten: Mehrere Zeugen melden denselben Fall
var _known_cases := {}
var _counted_at := {}                     # Art der Tat -> wann sie zuletzt zählte (`repeat`)
var _robbery_t := -99.0
var _bearings: Array[Vector2] = []        # Richtungen, aus denen die letzten Wagen kamen
var _rails: Array = []                    # Gleise der Stadtbahn (je ein PackedVector3Array), einmal gelesen
var _rails_read := false
var _search_pos_last := Vector3(1.0e6, 0.0, 1.0e6)


func setup(g: Node) -> void:
	game = g
	if not B.ENABLED:
		print("Fahndung: aus (WantedBalance.ENABLED)")
		return
	_rng.seed = B.WITNESS_SEED
	_ems_rng.seed = B.EMS_SEED
	if B.HUD_ENABLED and game.get("player") != null and game.player.get("camera") != null:
		hud = WantedHud.new()
		hud.name = "Anzeige"
		add_child(hud)
		hud.setup(game.player.camera)
	if game.get("patrol") != null:
		game.patrol.keep_fn = func() -> bool: return level > 0
		game.patrol.rule_fn = _patrol_rule
		game.patrol.officer_down.connect(_on_officer_down)
		_setup_reserve(game.patrol.reserve)
		if B.RIDE_STOP_ENABLED:
			ride_stop = RideStop.new()
			ride_stop.name = "Fahrgast"
			add_child(ride_stop)
			ride_stop.setup(self)
			game.patrol.cabin = ride_stop
	Events.on("crime", _on_crime)
	Events.on("alarm", _on_alarm)
	Events.on("carjack_police_called", _on_carjack_call)
	Events.on("vehicle_entered", _on_vehicle_entered)
	Events.on("traffic_crew_out", _on_crew_out)
	Events.on("vehicle_burning", _on_burning)
	Events.on("fire_started", _on_fire)
	Events.on("cheats_collect", _on_cheats_collect)
	Events.on("shop_entered", _on_shop_entered)
	Events.on("shop_left", _on_shop_left)
	Events.on("home_entered", _on_shop_entered)       # Auftrag 56 (`home`): die eigene Wohnung ist ein Versteck wie ein Laden
	Events.on("home_left", _on_shop_left)
	Events.on("wanted_cool", _on_cool)
	Events.on("player_outfit", _on_outfit)
	Events.on("phone_opened", _on_phone_opened)          # Auftrag 56: die Sterne rücken neben das Handy
	Events.on("phone_closed", _on_phone_closed)
	GameState.arrested.connect(_on_arrested)
	GameState.gave_up.connect(func(_l: float, _h: float) -> void: clear("gave_up"))
	GameState.register_section(SAVE_ID, _save, _load, _reset)
	enabled = true
	print("Fahndung: bereit (Zeugen %s, Wagen %s, Rettung %s, Feuerwehr %s)" % [B.WITNESSES_ENABLED, B.CARS_ENABLED, B.EMS_ENABLED, B.FIRE_ENABLED])


## Auftrag 56: Sanitäter und Feuerwehrleute stehen fertig im Vorrat der Streife (`figure_reserve.gd`).
func _setup_reserve(reserve: Node) -> void:
	if reserve == null or game.get("peds") == null:
		return
	reserve.call("add_kind", "sanitaeter", game.peds, B.EMS_RESERVE if B.EMS_ENABLED else 0, "crew_ems", 70000, _dress_crew.bind(true))
	reserve.call("add_kind", "feuerwehr", game.peds, B.FIRE_RESERVE if B.FIRE_ENABLED else 0, "crew_fire", 71000, _dress_crew.bind(false))
	reserve.connect("returned", func(o: Pedestrian) -> void:
		for u in units:
			(u.get("officers", []) as Array).erase(o)
			(u.get("crew", []) as Array).erase(o))


## Mannschaft zurück in den Vorrat.
func _crew_home(u: Dictionary) -> void:
	var patrol := _patrol()
	for c in (u.get("crew", []) as Array).duplicate():
		if not is_instance_valid(c):
			continue
		if patrol != null and patrol.reserve != null:
			patrol.reserve.give(c)
		else:
			(c as Node).queue_free()
	u["crew"] = []


func _exit_tree() -> void:
	Events.off("crime", _on_crime)
	Events.off("alarm", _on_alarm)
	Events.off("carjack_police_called", _on_carjack_call)
	Events.off("vehicle_entered", _on_vehicle_entered)
	Events.off("traffic_crew_out", _on_crew_out)
	Events.off("vehicle_burning", _on_burning)
	Events.off("fire_started", _on_fire)
	Events.off("cheats_collect", _on_cheats_collect)
	Events.off("shop_entered", _on_shop_entered)
	Events.off("shop_left", _on_shop_left)
	Events.off("home_entered", _on_shop_entered)
	Events.off("home_left", _on_shop_left)
	Events.off("wanted_cool", _on_cool)
	Events.off("player_outfit", _on_outfit)
	Events.off("phone_opened", _on_phone_opened)
	Events.off("phone_closed", _on_phone_closed)


# ====================================================================================================== Hilfen

func _traffic() -> Node:
	var systems: Dictionary = game.get("systems") if game.get("systems") != null else {}
	var t: Node = systems.get("traffic")
	if t == null or not bool(t.get("enabled")):
		return null
	return t


func _patrol() -> Patrol:
	return game.get("patrol") as Patrol


func _player_pos() -> Vector3:
	return game.call("player_pos") if game.has_method("player_pos") else Vector3.ZERO


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() + (WorldDepth.WAY if WorldDepth.apart(a, b) else 0.0)          # oben und unten sind weit auseinander (Auftrag 62)


func _nav_point(p: Vector3) -> Vector3:
	var map := _nav_map()
	if map == RID():
		return p
	return NavPoints.closest_any(map, p)          # auch auf der Fahrbahn (Auftrag 56)


func _nav_map() -> RID:
	var peds_mgr: Node = game.get("peds")
	if peds_mgr != null and peds_mgr.get("region") != null:
		return (peds_mgr.region as NavigationRegion3D).get_world_3d().navigation_map
	return RID()


func _toast(text: String, kind := "warn") -> void:
	GameState.toast.emit(text, kind)


## Wie sieht der Täter gerade aus? Zu Fuß oder im Fahrzeug (Modell, Farbe). `key` unterscheidet jedes Fahrzeug einzeln.
func signature() -> Dictionary:
	var mode: String = game.call("player_mode") if game.has_method("player_mode") else ""
	if mode == "car":
		var cv: Node = game.get("current_vehicle")
		var model := String(cv.get("model_name")) if cv != null and cv.get("model_name") != null else "Auto"
		var col: Color = cv.get("paint_color") if cv != null and cv.get("paint_color") != null else Color.GRAY
		var cname := color_name(col)
		return {"key": "veh:%d" % cv.get_instance_id(), "on_foot": false, "model": model, "color_name": cname, "text": "%s, %s" % [model, cname]}
	if mode == "bike":
		var m: Node = game.get("riding").mounted if game.get("riding") != null else null
		var id := m.get_instance_id() if m != null else 0
		return {"key": "veh:%d" % id, "on_foot": false, "model": "Motorrad" if m != null and m.get("kind") == "motorbike" else "Rad", "color_name": "",
				"text": "auf einem Motorrad" if m != null and m.get("kind") == "motorbike" else "auf einem Rad"}
	return {"key": _foot_key, "on_foot": true, "model": "", "color_name": "", "text": _foot_text}


static func color_name(c: Color) -> String:
	if c.v < 0.22:
		return "schwarz"
	if c.s < 0.14:
		return "weiß" if c.v > 0.82 else ("silbern" if c.v > 0.5 else "grau")
	var h := c.h * 360.0
	if h < 18.0 or h >= 335.0:
		return "rot"
	if h < 45.0:
		return "orange" if c.v > 0.5 else "braun"
	if h < 70.0:
		return "gelb"
	if h < 165.0:
		return "grün"
	if h < 255.0:
		return "blau"
	return "violett"


func matches_description() -> bool:
	return description.is_empty() or String(description["key"]) == String(signature()["key"])


## Fahndungsstufe zu einem Wert.
static func level_for(h: float) -> int:
	var n := 0
	for t in B.STAR_AT:
		if h >= float(t):
			n += 1
	return n


## Lagestufe zu einem Wert (0 bis 14).
static func stage_for(h: float) -> int:
	var n := 0
	for i in range(1, B.STAGES.size()):
		if h >= float(B.STAGES[i]["from"]):
			n = i
	return n


func rule() -> Dictionary:
	return B.STAGES[stage]


## Was die Streife wissen muss: so viele Beamte höchstens auf den Beinen, so lange Pause zwischen zwei Trupps zu Fuß.
func _patrol_rule() -> Dictionary:
	return {} if level <= 0 else {"limit": int(rule()["officers"]), "pause": float(rule()["pause"])}


# ====================================================================================================== Zeugen

## Wer könnte dieses Verbrechen an `pos` sehen? Abstand, Blickrichtung (Kegel), freie Sichtlinie; nächste zuerst.
func find_witnesses(pos: Vector3) -> Array:
	var out: Array = []
	var seen := {}
	for group in ["pedestrians", "clerks", "shoppers"]:
		for n in get_tree().get_nodes_in_group(group):
			var ped := n as Pedestrian
			if ped == null or seen.has(ped) or not can_witness(ped, pos):
				continue
			seen[ped] = true
			out.append(ped)
	out.sort_custom(func(a: Pedestrian, b: Pedestrian) -> bool: return _flat(a.global_position, pos) < _flat(b.global_position, pos))
	return out


func can_witness(ped: Pedestrian, pos: Vector3) -> bool:
	if not is_instance_valid(ped) or not ped.is_inside_tree() or ped.dead or ped.role == "officer" or ped.role == "dealer":
		return false
	if ped.has_meta("crew") or ped.state in DOWNED or ped.is_protected():
		return false
	var d := _flat(ped.global_position, pos)
	if d > B.WITNESS_RANGE or absf(ped.global_position.y - pos.y) > 6.0:
		return false
	if d > B.WITNESS_NEAR:
		var face := Vector3(sin(ped.look_yaw), 0.0, cos(ped.look_yaw))
		var to := Vector3(pos.x - ped.global_position.x, 0.0, pos.z - ped.global_position.z).normalized()
		if rad_to_deg(acos(clampf(face.dot(to), -1.0, 1.0))) > B.WITNESS_FOV_DEG * 0.5:
			return false
	var eye := ped.global_position + Vector3(0.0, B.WITNESS_EYE, 0.0)
	var q := PhysicsRayQueryParameters3D.create(eye, pos + Vector3(0.0, 1.2, 0.0), 1)
	return ped.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _is_witness(ped: Pedestrian) -> bool:
	for w in witnesses:
		if w["ped"] == ped:
			return true
	return false


func _on_crime(d: Dictionary) -> void:
	if not enabled:
		return
	var kind := String(d.get("kind", ""))
	var pos: Vector3 = d.get("pos", Vector3.ZERO)
	var crime: Dictionary = B.CRIMES.get(kind, {})
	if float(d.get("severity", 100.0)) < float(crime.get("severity", 0.0)):
		return
	if kind == "robbery":
		_robbery_t = _clock
	_case += 1
	# Sieht eine Streife es selbst, zählt es sofort
	var patrol := _patrol()
	# Ein Toter weit vor dir zählt auch dann sofort, wenn sie dich dabei sehen (vorher blieb es bei „Schüsse“)
	if patrol != null and patrol.enabled and (patrol.seen_by_any(pos) != null or kind == "kill" and _cops_see()):
		_note_crime_place(pos)
		_remember_player()
		_known_cases[_case] = true
		_count_crime(kind, B.SEEN_BY_COP_FACTOR)
	if B.RADIO_ENABLED and kind in ["shot", "shot_loud", "kill"] and _clock >= _radio_until and patrol != null and patrol.enabled:
		for c in patrol.all_cops():
			if patrol._active(c) and _flat(c.global_position, pos) <= B.RADIO_RANGE:
				_radio_until = _clock + B.RADIO_STAY
				_next_car_at = minf(_next_car_at, _clock + B.RADIO_DELAY)
				_wave_left = maxi(_wave_left, B.RADIO_EXTRA_CARS)
				_resp_t = 0.0
				break
	if not B.WITNESSES_ENABLED or crime.is_empty():
		return
	var n := 0
	for ped in find_witnesses(pos):
		if n >= B.WITNESS_PER_CRIME:
			break
		if _upgrade_call(ped, kind, pos):
			n += 1
			continue
		if witnesses.size() >= B.WITNESS_MAX:
			break
		if _is_witness(ped) or _clock < float(_cooldown.get(ped.get_instance_id(), -99.0)):
			continue
		_begin_call(ped, kind, pos)
		n += 1


## Wer schon anruft und jetzt Schlimmeres sieht, meldet das Schlimmere (erst der Schuss, dann der Tote). Der Anruf dauert nicht länger.
func _upgrade_call(ped: Pedestrian, kind: String, pos: Vector3) -> bool:
	for w in witnesses:
		if w["ped"] == ped:
			if float((B.CRIMES[kind] as Dictionary)["points"]) <= float((B.CRIMES.get(w["kind"], {}) as Dictionary).get("points", 0.0)):
				return false
			w["kind"] = kind
			w["pos"] = pos
			w["case"] = _case
			return true
	return false


func _begin_call(ped: Pedestrian, kind: String, pos: Vector3) -> void:
	var total := _rng.randf_range(B.WITNESS_CALL_MIN, B.WITNESS_CALL_MAX)
	witnesses.append({"ped": ped, "kind": kind, "pos": pos, "left": total, "total": total, "desc": signature(), "case": _case})
	_cooldown[ped.get_instance_id()] = _clock + B.WITNESS_COOLDOWN + total
	stats["calls"] += 1
	if ped.state in [Pedestrian.State.WANDER, Pedestrian.State.PAUSE, Pedestrian.State.STAND]:
		ped.stand_still(true)             # telefoniert mit dem Handy in der Hand
	Events.send("witness_calling", {"ped": ped, "kind": kind, "pos": pos, "seconds": total})


func _tick_witnesses(delta: float) -> void:
	for w in witnesses.duplicate():
		# Ein freigegebener Passant lässt sich keiner getypten Variable zuweisen (14000 Skriptfehler im Prüflauf): erst prüfen (qa)
		var ped_ref: Variant = w["ped"]
		var ped: Pedestrian = ped_ref as Pedestrian if is_instance_valid(ped_ref) else null     # eine freigegebene Figur (Auftrag 55, stream2) ist kein Skriptfehler
		var why := ""
		if ped == null:
			why = "gone"
		elif ped.dead or ped.state in DOWNED:
			why = "hit"                           # getroffen: kein Anruf
		elif ped.state == Pedestrian.State.THREAT:
			why = "threatened"                    # bedroht (Hände hoch): kann nicht telefonieren
		elif _flat(ped.global_position, w["pos"]) > B.WITNESS_FLEE_ABORT:
			why = "fled"                          # rennt weit weg: kein Anruf mehr
		if why != "":
			witnesses.erase(w)
			stats["calls_aborted"] += 1
			Events.send("witness_aborted", {"ped": ped, "why": why})
			continue
		w["left"] = float(w["left"]) - delta
		if float(w["left"]) <= 0.0:
			witnesses.erase(w)
			_report(w)


## Eine Tat ist bei der Polizei bekannt: Der Wert steigt um ihre Punkte und liegt danach mindestens auf ihrem `floor`.
func _count_crime(kind: String, factor: float) -> void:
	var crime: Dictionary = B.CRIMES.get(kind, {})
	var points := float(crime.get("points", B.DEFAULT_POINTS))
	if crime.has("repeat") and _clock - float(_counted_at.get(kind, -99.0)) < B.REPEAT_WINDOW:
		points = float(crime["repeat"])
	_counted_at[kind] = _clock
	set_heat(maxf(heat + points * factor, float(crime.get("floor", 0.0))))


## Ein Beamter ist gefallen (tot, bewusstlos oder schwer verletzt). Das geht sofort über Funk, auch ohne Zeugen.
func _on_officer_down(o: Pedestrian) -> void:
	if not enabled:
		return
	stats["cops_down"] = int(stats["cops_down"]) + 1
	if _flat(o.global_position, _player_pos()) > B.RADIO_RANGE * 1.5:
		return                                   # weit weg vom Spieler: Das war er nicht
	_remember_player()
	_last_seen_t = _clock
	set_heat(maxf(heat + B.COP_DOWN_POINTS, B.COP_DOWN_FLOOR))


func _on_alarm(_d: Dictionary) -> void:
	if enabled and _clock - _robbery_t < 60.0:
		_note_crime_place(_player_pos())
		set_heat(maxf(heat, B.ROBBERY_ALARM_FLOOR))


## Der Anruf ist durch: Wert und Aufmerksamkeit steigen, die Streife sucht am Ort, die Täterbeschreibung steht.
func _report(w: Dictionary) -> void:
	var kind := String(w["kind"])
	var pos: Vector3 = w["pos"]
	var crime: Dictionary = B.CRIMES.get(kind, {})
	_report_times.append(_clock)
	var recent := 0
	for t in _report_times:
		if _clock - t <= 20.0:
			recent += 1
	_report_times = _report_times.filter(func(t: float) -> bool: return _clock - t <= 20.0)
	_note_crime_place(pos)
	# Auftrag 65: Zwei Zeugen derselben Tat machen daraus nicht zwei Taten, jede weitere Meldung zählt nur einen Zuschlag
	var known := _known_cases.has(w.get("case", -1))
	_known_cases[w.get("case", -1)] = true
	if known:
		_add_heat(float(crime.get("points", B.DEFAULT_POINTS)) * B.REPORT_BONUS)
	else:
		_count_crime(kind, 1.0 + B.REPORT_BONUS * float(maxi(recent - 1, 0)))
	GameState.set_attention(maxf(GameState.attention, minf(float(crime.get("attention", 30.0)), B.REPORT_ATTENTION_MAX)))
	_set_description(w["desc"])
	stats["reports"] += 1
	_toast("Jemand hat die Polizei gerufen: %s." % String(crime.get("text", "Verbrechen")))
	Events.send("wanted_reported", {"pos": pos, "kind": kind, "ped": w["ped"]})
	if level > 0:
		_search_here()


## Der Spieler steigt in ein Einsatzfahrzeug aus dem Verkehr (Streife, Rettung, Feuerwehr): sofort Fahndungswert und Meldung.
func _on_vehicle_entered(d: Dictionary) -> void:
	if not enabled or not B.EMERGENCY_THEFT_ENABLED:
		return
	var info: Dictionary = d.get("info", {})
	var kind := String(info.get("kind", ""))
	if kind != "police" and kind != "ambulance" and kind != "fire":
		return
	_note_crime_place(_player_pos())
	_add_heat(B.EMERGENCY_THEFT_POINTS)
	if kind == "police" and int(info.get("crew", 0)) > 0 and level < B.POLICE_THEFT_LEVEL:
		set_heat(float(B.STAR_AT[B.POLICE_THEFT_LEVEL - 1]) + 2.0)
	_toast("Einsatzwagen geklaut. Die Leitstelle hat den Wagen auf dem Schirm.", "bad")
	_set_description(signature())


## Die Besatzung eines Einsatzwagens steigt aus, weil der Spieler ihn nimmt, rammt oder bedroht (Auftrag 56, `TrafficSystem._crew_out`).
## Beamte in Uniform kommen an beiden Seiten heraus, ziehen und rufen Verstärkung; Feuerwehrleute gehen auf den Dieb los, Sanitäter
## weichen zurück. Niemand davon ist ein gewöhnlicher Passant.
func _on_crew_out(d: Dictionary) -> void:
	var patrol := _patrol()
	if not enabled or patrol == null or not patrol.enabled:
		return
	d["claimed"] = true
	var xf: Transform3D = d["xf"]
	var kind := String(d["kind"])
	var reason := String(d["reason"])
	var u := {}
	for x in units:
		if x["veh"] == d["veh"]:
			u = x
	if kind != "police":
		_loose_crew_out(d, xf, kind)
		return
	var team := String(d["model"]) == TrafficBalance.TEAM_MODEL
	var out: Array = []
	for k in int(d["count"]):
		var o := patrol.add_officer_at(_door_at(xf, float(d["hl"]), float(d["hw"]), k), false, B.TEAM_LIMIT, "einsatzzug" if team else "beamter")
		if o == null:
			break
		o.look_yaw = o.yaw_to(_player_pos())
		out.append(o)
		stats["officers_out"] += 1
	if not u.is_empty():
		u["exits"] = []
		(u["officers"] as Array).append_array(out)
		if String(u["state"]) == "going":
			u["state"] = "arrived"
			u["arr_t"] = _clock
	if reason == "ram":
		_remember_player()
		patrol.on_crime("assault", xf.origin)
		if not patrol.chasing:
			patrol.attack_on_crew(0.0)
	else:
		_remember_player()
		patrol.attack_on_crew(B.CREW_HOSTILE)
		if reason == "threat":
			_add_heat(B.EMERGENCY_THEFT_POINTS)


## Türen auf beiden Seiten: gerade Nummern an der Fahrerseite (links), ungerade rechts, weitere nach hinten versetzt.
func _door_at(xf: Transform3D, hl: float, hw: float, k: int) -> Vector3:
	return xf * Vector3((hw + 0.75) * (-1.0 if k % 2 == 0 else 1.0), 0.1, -hl * 0.12 + floorf(k * 0.5) * 1.1)


func _loose_crew_out(d: Dictionary, xf: Transform3D, kind: String) -> void:
	var patrol := _patrol()
	for k in mini(int(d["count"]), 2):
		var c := patrol.reserve.take("sanitaeter" if kind == "ambulance" else "feuerwehr", _nav_point(_door_at(xf, float(d["hl"]), float(d["hw"]), k)))
		c.look_yaw = c.yaw_to(_player_pos())
		c.confront(_player_pos(), kind == "fire")
		_loose.append({"ped": c, "until": _clock + B.CREW_LOOSE_TIME})


## Leute ohne Wagen gehen zurück in den Vorrat, sobald ihre Zeit um ist und der Spieler sie nicht mehr vor sich hat.
func _tick_loose() -> void:
	for e in _loose.duplicate():
		var ref: Variant = e["ped"]
		if not is_instance_valid(ref):
			_loose.erase(e)
			continue
		var c: Pedestrian = ref
		if _clock < float(e["until"]) or _flat(c.global_position, _player_pos()) < 45.0:
			continue
		_loose.erase(e)
		_patrol().reserve.give(c)


func _on_carjack_call(d: Dictionary) -> void:
	if not enabled:
		return
	_note_crime_place(d.get("pos", _player_pos()))
	_add_heat(B.CARJACK_CALL_POINTS)
	_set_description(signature())


## Wo der Täter vermutlich ist: war er beim Verbrechen in der Nähe, steht er dort noch, sonst der Tatort.
func _note_crime_place(pos: Vector3) -> void:
	var pl := _player_pos()
	last_known = pl if _flat(pl, pos) < 40.0 else pos


func _remember_player() -> void:
	last_known = _player_pos()
	if description.is_empty():
		_set_description(signature())


func _set_description(desc: Dictionary) -> void:
	var changed := description.is_empty() or String(description.get("key", "")) != String(desc.get("key", ""))
	description = desc.duplicate()
	if changed:
		Events.send("wanted_description", {"model": desc.get("model", ""), "color_name": desc.get("color_name", ""),
				"on_foot": desc.get("on_foot", true), "text": desc.get("text", ""), "pos": last_known})


# ====================================================================================================== Stufe

func _add_heat(points: float) -> void:
	set_heat(heat + points)


func set_heat(h: float) -> void:
	heat = clampf(h, 0.0, B.HEAT_MAX)
	_update_level()


## Setzt die Stufe auf genau `n` (Testmenü, Prüfungen): der Wert liegt knapp über der Schwelle, der Täter steht hier.
func set_level(n: int) -> void:
	if n <= 0:
		clear("set")
		return
	last_known = _player_pos()
	if description.is_empty():
		_set_description(signature())
	set_heat(float(B.STAR_AT[clampi(n, 1, 5) - 1]) + 2.0)


func _update_level() -> void:
	var old := level
	level = level_for(heat)
	var was := stage
	stage = stage_for(heat)
	if stage > was:
		# Eine schlimmere Lage: was jetzt fehlt, fährt ohne Atempause los
		_wave_left = maxi(int(rule()["cars"]) - _on_duty(), 0)
		_wave_at = -1.0
		if int(B.STAGES[was]["cars"]) == 0:
			_next_car_at = _clock + B.FIRST_CAR_DELAY
	_sync_hud()
	if level == old:
		return
	stats["level_max"] = maxi(int(stats["level_max"]), level)
	Events.send("wanted_level", {"level": level, "old": old})
	if level > old:
		_toast("Fahndungsstufe %d" % level)
		_next_car_at = minf(_next_car_at, _clock + B.FIRST_CAR_DELAY) if _next_car_at > _clock else _clock + B.FIRST_CAR_DELAY
		if old == 0:
			_search_here()
	elif level == 0:
		_toast("Die Fahndung ist vorbei.", "info")
		_stand_down()


## Alles auf Anfang: Wert 0, Wagen fahren ab, Verstärkung geht (Festnahme, Aufgeben, Spielstart, Testmenü).
func clear(why := "") -> void:
	if why == "arrest" or why == "gave_up":
		# Schnitt (Blende): Die Streife hat ihre Leute schon weggeschickt, sie gelten als wieder eingestiegen
		for u in units:
			if String(u["role"]) in ["patrol", "block"] and String(u["state"]) in ["arrived", "boarding", "resume"] and u["veh"] != null:
				(u["veh"] as TrafficVeh).crew = 2
				u["officers"] = []
				u["exits"] = []
	heat = 0.0
	description = {}
	var old := level
	level = 0
	stage = 0
	_wave_left = 0
	_wave_at = -1.0
	witnesses.clear()
	_sync_hud()
	if old > 0:
		Events.send("wanted_level", {"level": 0, "old": old})
	_stand_down()


func _stand_down() -> void:
	var patrol := _patrol()
	if GameState.attention > 0.0 and heat <= 0.0:
		GameState.set_attention(0.0)
	if patrol != null:
		patrol.search_left = 0.0
		if patrol.chasing:
			patrol.end_chase()
	for u in units.duplicate():                  # erst einsteigen lassen, wer einen Wagen hat, dann geht der Rest zu Fuß
		if String(u["role"]) in ["patrol", "block"]:
			_release_unit(u)
	if patrol != null:
		patrol.dismiss_reinforcements()


func _on_arrested(_grams: int, _money: float) -> void:
	stats["arrests"] += 1
	var lv := level
	clear("arrest")
	if lv > 0:
		_toast("Festnahme bei Fahndungsstufe %d: Ware und ein Teil des Geldes sind weg." % lv, "loss")


func _on_phone_opened(d: Dictionary) -> void:
	if hud != null:
		hud.shift_by(float(d.get("width", 0.0)))


func _on_phone_closed(_d: Dictionary) -> void:
	if hud != null:
		hud.shift_by(0.0)


func _on_shop_entered(d: Dictionary) -> void:
	_in_shop = not d.has("house")            # Auftrag 62: Ein Laden mit offener Tür ist kein Versteck, die Polizei kommt hinterher


## Auftrag 56 (`home`): Schlafen, Duschen, Umziehen ohne Sichtkontakt lassen die Fahndung abkühlen.
func _on_cool(d: Dictionary) -> void:
	heat = maxf(heat - maxf(float(d.get("amount", 0.0)), 0.0), 0.0)
	_update_level()


## Auftrag 56 (`home`): neue Kleidung. In der ersten (`first`) bleibt alles beim Alten.
func _on_outfit(d: Dictionary) -> void:
	var first := bool(d.get("first", true))
	_foot_key = "foot" if first else "foot:%s" % d.get("id", "")
	_foot_text = "zu Fuß" if first else "zu Fuß, %s" % d.get("text", "")


func _on_shop_left(_d: Dictionary) -> void:
	_in_shop = false


## Erkennt eine Streife den Täter? Mit passendem Fahrzeug oder zu Fuß sofort; in einem anderen Fahrzeug erst nach
## `RECOGNIZE_TIME` Sekunden Sicht (dann gilt das neue Bild).
func _cops_see() -> bool:
	if seen_override >= 0:
		return seen_override == 1
	var patrol := _patrol()
	return patrol != null and patrol.enabled and patrol.last_seen


func _tick_level(delta: float) -> void:
	var attn_heat := minf(GameState.attention * B.ATTENTION_TO_HEAT, B.ATTENTION_HEAT_MAX)
	if attn_heat > heat:
		heat = minf(attn_heat, B.HEAT_MAX)
	var saw := _cops_see()
	recognized = false
	if saw:
		if matches_description() or level == 0:
			recognized = true
			_unknown_seen = 0.0
		else:
			_unknown_seen += delta
			if _unknown_seen >= B.RECOGNIZE_TIME:
				_set_description(signature())
				_unknown_seen = 0.0
				recognized = true
	else:
		_unknown_seen = maxf(_unknown_seen - delta, 0.0)
	if recognized and heat > 0.0:
		if description.is_empty():
			_set_description(signature())
		last_known = _player_pos()
		_last_seen_t = _clock
		if level >= B.SEEN_RAISE_LEVEL:
			# Dauer: Je länger es geht, desto mehr schicken sie, aber dein Stern bleibt derselbe
			var top := (float(B.STAR_AT[level]) if level < 5 else B.HEAT_MAX) - 0.5
			heat = maxf(heat, minf(heat + B.DURATION_RISE * delta, top))
		if level >= B.SEEN_RAISE_LEVEL and GameState.attention < B.ATTENTION_ON_SIGHT:
			GameState.set_attention(B.ATTENTION_ON_SIGHT)
	elif heat > 0.0 and _clock - _last_seen_t > B.LOST_SIGHT_GRACE:
		var rate: float = float(B.DECAY[maxi(level, 1)])
		if _in_shop:
			rate *= B.SHOP_DECAY
		if not matches_description():
			rate *= B.SWAP_DECAY
		if _flat(_player_pos(), last_known) > B.HIDDEN_DISTANCE:
			rate *= B.HIDDEN_DECAY
		heat = maxf(heat - rate * delta, 0.0)
	_update_level()


var _last_seen_t := -99.0
var _loose: Array = []                   # [{ped, until}]: Sanitäter und Feuerwehrleute, deren Wagen weg ist (Auftrag 56)


# ====================================================================================================== Reaktion der Polizei

func _search_here() -> void:
	var patrol := _patrol()
	if patrol == null or not patrol.enabled or level < B.SEARCH_FROM_LEVEL:
		return
	_search_pos_last = last_known
	patrol.begin_search(_nav_point(last_known), B.SEARCH_SECONDS)


func _tick_response(delta: float) -> void:
	_resp_t -= delta
	if _resp_t > 0.0:
		return
	_resp_t = 0.5
	var patrol := _patrol()
	if level <= 0:
		return
	if patrol != null and patrol.enabled:
		if not patrol.chasing and (patrol.search_left < 6.0 or _flat(_search_pos_last, last_known) > 8.0):
			_search_here()
		if level >= B.HOSTILE_AT_LEVEL and (patrol.chasing or patrol.search_left > 0.0):
			patrol.hostile_left = maxf(patrol.hostile_left, B.HOSTILE_REFRESH)
	if not B.CARS_ENABLED or _traffic() == null:
		return
	_tick_waves()
	_send_cars()
	_send_home_surplus()


## Zählt dieser Wagen zum Einsatz? Nicht, wer heimfährt, leer steht oder zerstört ist: Dafür kommt Ersatz.
func _is_on_duty(u: Dictionary) -> bool:
	return String(u["role"]) in ["patrol", "block"] and not (String(u["state"]) in GONE_STATES) and not u.has("wrecked")


func _on_duty() -> int:
	return units.filter(_is_on_duty).size()


## Rettung und Feuerwehr, die kommen, da sind oder noch in der Nähe heimfahren: Sie zählen in die Obergrenze, und erst wenn sie weg
## sind, kommt der nächste Rettungswagen.
func _rescue_near() -> int:
	var n := 0
	for u in units:
		if not (String(u["role"]) in ["ems", "fire"]):
			continue
		if String(u["state"]) != "leaving" or _flat(Vector3(u["veh"].pos.x, 0.0, u["veh"].pos.y), _player_pos()) < B.HOME_NEAR:
			n += 1
	return n


## So viele Polizeiwagen dürfen gerade im Einsatz sein.
func police_budget() -> int:
	var cap := int(rule()["cars"])
	return 0 if cap == 0 else maxi(cap - _rescue_near(), 1)


## Ersatz für Ausfälle kommt in Wellen: erst die Atempause der Lagestufe, dann alle fehlenden Wagen, einer nach dem anderen, und nur,
## solange sie wissen, wo du bist. Die ersten Wagen einer schlimmeren Lage fahren ohne Pause (`_update_level`).
func _tick_waves() -> void:
	var missing := police_budget() - _on_duty()
	if missing <= 0:
		_wave_left = 0
		_wave_at = -1.0
		return
	if _wave_left > 0:
		return
	if _wave_at < 0.0:
		_wave_at = _clock + float(rule()["pause"])
	elif _clock >= _wave_at and _clock - _last_seen_t < B.WAVE_SEEN:
		_wave_left = missing
		_wave_at = -1.0
		stats["waves"] = int(stats["waves"]) + 1
		if level >= 3:
			_toast("Neue Einheiten sind unterwegs.")


func _send_cars() -> void:
	if _wave_left <= 0 or _on_duty() >= police_budget() or _on_duty() + _homebound_near() >= int(rule()["cars"]) + 1:
		return
	var blocks := mini(int(rule()["blocks"]), int(police_budget() * B.BLOCK_SHARE))
	if _count_units("block") < blocks and _clock >= _next_block_at:
		_next_block_at = _clock + B.CAR_INTERVAL
		if dispatch_block().is_empty():
			_next_block_at = _clock + 1.5
		else:
			_wave_left -= 1
			return
	if _count_units("patrol") < police_budget() - blocks and _clock >= _next_car_at:
		_next_car_at = _clock + float(rule()["every"])
		if dispatch_patrol_car(_surround_target()).is_empty():
			_next_car_at = _clock + 1.5     # Einfahrt gerade zugestellt: bald noch einmal versuchen
		else:
			_wave_left -= 1


## Wer gerade erst heimfährt und noch in der Nähe ist, hält neue Wagen auf (sonst stauen sie sich vor Ort).
func _homebound_near() -> int:
	var n := 0
	for u in units:
		if String(u["state"]) == "leaving" and _clock - float(u.get("left_t", -99.0)) < B.HOME_WAIT and u["veh"] != null \
				and _flat(Vector3(u["veh"].pos.x, 0.0, u["veh"].pos.y), _player_pos()) < B.HOME_NEAR:
			n += 1
	return n


## Sinkt die Lage, fahren überzählige Wagen ab: erst Sperren und Mannschaftswagen, die es auf dieser Stufe nicht gibt, dann wer noch
## unterwegs ist, dann der am weitesten entfernte. Vorher blieben alle, bis die Stufe gar keine Wagen mehr kannte (bei 2 Sternen sechs).
func _send_home_surplus() -> void:
	var duty := units.filter(_is_on_duty)
	var blocks := _count_units("block") - int(rule()["blocks"])
	var teams := _count_teams() - int(rule()["teams"])
	if duty.size() <= police_budget() and blocks <= 0 and teams <= 0:
		_surplus_at = -1.0
		return
	if _surplus_at < 0.0:
		_surplus_at = _clock + B.SURPLUS_DELAY
	if _clock < _surplus_at:
		return
	_surplus_at = _clock + B.SURPLUS_EVERY
	var best: Dictionary = {}
	var best_score := -INF
	for u in duty:
		var score := _flat(Vector3(u["veh"].pos.x, 0.0, u["veh"].pos.y), _player_pos()) * 0.001
		if blocks > 0 and String(u["role"]) == "block":
			score += 100.0
		if teams > 0 and bool(u.get("team", false)):
			score += 50.0
		if String(u["state"]) == "going":
			score += 10.0
		if score > best_score:
			best_score = score
			best = u
	_release_unit(best)


func _count_units(role: String) -> int:
	var n := 0
	for u in units:
		if String(u["role"]) == role and _is_on_duty(u):
			n += 1
	return n


func _count_teams() -> int:
	var n := 0
	for u in units:
		if bool(u.get("team", false)) and _is_on_duty(u):
			n += 1
	return n


## Zielpunkt für den nächsten Streifenwagen: ab `SURROUND_FROM_LEVEL` reihum rund um den letzten bekannten Ort, damit die Wagen
## von verschiedenen Seiten kommen und den Spieler umzingeln (feste Reihenfolge nach Zähler, kein Zufall).
func _surround_target() -> Vector3:
	if level < B.SURROUND_FROM_LEVEL or B.SURROUND_RADIUS <= 0.0:
		return last_known
	var a := float(_serial) * 2.4
	return last_known + Vector3(cos(a), 0.0, sin(a)) * B.SURROUND_RADIUS


## Ein Streifenwagen fährt von einer Einfahrt am Rand zu `target`. Gibt die Einheit zurück oder null.
func dispatch_patrol_car(target: Vector3, team := false) -> Dictionary:
	var traffic := _traffic()
	if traffic == null or not B.CARS_ENABLED:
		return {}
	_serial += 1
	var want_team := _count_teams() < int(rule()["teams"])
	var v: TrafficVeh = traffic.emergency_dispatch("police", target, {"job": _serial, "team": team or want_team, "avoid": _bearings, "avoid_cost": B.DIRECTION_COST})
	if v == null:
		return {}
	_bearings.append((v.pos - Vector2(target.x, target.z)).normalized())
	if _bearings.size() > 3:
		_bearings.pop_front()
	var u := {"role": "patrol", "team": v.model == TrafficBalance.TEAM_MODEL, "veh": v, "state": "going", "t0": _clock, "target": target, "officers": [], "low_since": -1.0}
	units.append(u)
	stats["cars_sent"] += 1
	Events.send("emergency_dispatched", {"kind": "police", "pos": target})
	if v.node != null:
		Events.send("marker_add", {"id": "wanted:car:%d" % _serial, "node": v.node, "label": "Einsatzzug" if bool(u["team"]) else "Streife", "kind": "police"})
		u["marker"] = "wanted:car:%d" % _serial
	return u


## Eine Straßensperre: ein Streifenwagen fährt zu einer Ausfahrt am Kartenrand, bleibt quer stehen, Beamte bleiben dabei.
func dispatch_block() -> Dictionary:
	var traffic := _traffic()
	if traffic == null or not B.CARS_ENABLED:
		return {}
	var net: TrafficNet = traffic.get("net")
	if net == null or net.sinks.is_empty():
		return {}
	var pl := _player_pos()
	var cands: Array = []
	for p2: Vector2 in (traffic.get("sim") as TrafficSim).exit_points(B.BLOCK_BACK):      # Auftrag 56: auch Straßen in der Nähe, nicht nur der Kartenrand
		var p3 := Vector3(p2.x, 0.0, p2.y)
		if _flat(p3, pl) < B.BLOCK_MIN_PLAYER:
			continue
		var taken := false
		for u in units:
			if String(u["role"]) == "block" and _flat(u["target"], p3) < 14.0:
				taken = true
		if not taken:
			cands.append([_flat(p3, pl), p3])
	if cands.is_empty():
		return {}
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var target: Vector3 = cands[0][1]
	_serial += 1
	var v: TrafficVeh = traffic.emergency_dispatch("police", target, {"job": _serial})
	if v == null:
		return {}
	var u := {"role": "block", "veh": v, "state": "going", "t0": _clock, "target": target, "officers": [], "low_since": -1.0}
	units.append(u)
	stats["blocks"] += 1
	Events.send("emergency_dispatched", {"kind": "police_block", "pos": target})
	return u


## Zustände, in denen eine Einheit nicht mehr zum Einsatz zählt: steigt ein und fährt heim, fährt heim, leer stehen gelassen.
const GONE_STATES := ["leaving", "boarding", "empty"]


## Der Wagen fährt heim. Sind seine Beamten draußen, steigen sie erst ein (Auftrag 56: vorher fuhr er leer davon).
func _release_unit(u: Dictionary) -> void:
	if String(u["state"]) in GONE_STATES:
		return
	if String(u["state"]) == "resume":           # sie steigen gerade ein, um hinterherzufahren: einsteigen ja, aber dann heim
		u["resume"] = false
		u["state"] = "boarding"
		return
	if String(u["state"]) == "arrived" and _begin_boarding(u, false):
		return
	_drive_home(u)


func _drive_home(u: Dictionary) -> void:
	var traffic := _traffic()
	if traffic != null and u["veh"] != null:
		(u["veh"] as TrafficVeh).door_open = false
		traffic.emergency_release(u["veh"])
	u["state"] = "leaving"
	u["left_t"] = _clock


## Die Beamten dieses Wagens laufen zurück und steigen ein; danach fährt er heim oder (`resume`) dem Gesuchten hinterher. Gibt false
## zurück, wenn es keinen Wagen mehr gibt, zu dem sie könnten.
func _begin_boarding(u: Dictionary, resume: bool) -> bool:
	var v: TrafficVeh = u["veh"]
	var patrol := _patrol()
	if v == null or patrol == null or v.state == "wreck" and v.hazard:
		return false
	var list: Array = []
	for o in u["officers"]:
		if is_instance_valid(o) and (o as Pedestrian).visible and patrol._active(o) and not (o as Pedestrian).shot_down:
			list.append(o)
	u["exits"] = []
	if list.is_empty() and v.crew <= 0:
		_leave_empty(u)                          # niemand mehr da, der fahren könnte
		return true
	for o in list:
		patrol.let_go(o)
	u["boarding"] = list
	u["board_t"] = _clock
	u["board_go"] = 0.0
	u["resume"] = resume
	u["state"] = "resume" if resume else "boarding"
	return true


func _leave_empty(u: Dictionary) -> void:
	u["state"] = "empty"
	u["empty_t"] = _clock
	(u["veh"] as TrafficVeh).horn = false
	_drop_marker(u)


## Der Wagen steht sofort nicht mehr auf Minikarte und großer Karte (Auftrag 65).
func _drop_marker(u: Dictionary) -> void:
	if u.has("marker"):
		Events.send("marker_remove", {"id": u["marker"]})
		u.erase("marker")


## Steht von den Beamten dieses Wagens noch einer auf den Beinen (oder kann wieder aufstehen)?
func _has_living_crew(u: Dictionary) -> bool:
	for o in u["officers"]:
		if is_instance_valid(o) and not Patrol.is_fallen(o):
			return true
	return false


## Leere Wagen und Wracks am Einsatzort: Mehr als `EMPTY_MAX` räumt jemand ab, sobald du nicht hinsiehst (die ältesten zuerst).
func _clear_empties(traffic: Node) -> void:
	var list := units.filter(func(u: Dictionary) -> bool: return String(u["state"]) == "empty" or u.has("wrecked"))
	for i in maxi(list.size() - B.EMPTY_MAX, 0):
		var v: TrafficVeh = list[i]["veh"]
		if v != null and v.node != null and traffic.sim.vehicles.has(v) and _flat(Vector3(v.pos.x, 0.0, v.pos.y), _player_pos()) > B.EMPTY_FAR \
				and not bool(traffic.sim.seen_fn.call(v.pos)):
			traffic.sim.remove_vehicle(v, "abandoned")


func _tick_boarding(u: Dictionary, v: TrafficVeh) -> void:
	var patrol := _patrol()
	var car := Vector3(v.pos.x, 0.0, v.pos.y)
	var again := _clock >= float(u["board_go"])
	if again:
		u["board_go"] = _clock + 1.2
	if v.model == TrafficBalance.TEAM_MODEL:
		v.door_open = true
	var late := _clock - float(u["board_t"]) > B.BOARD_TIME
	# Weit weg vom Spieler ruhen Figuren (`stream/actor_lod.gd`): Dort sieht niemand zu, nach ein paar Sekunden sitzen sie drin
	var away := _clock - float(u["board_t"]) > B.BOARD_AWAY and _flat(car, _player_pos()) > 60.0 and not bool(_traffic().sim.seen_fn.call(v.pos))
	var rest: Array = []
	var on_foot := false
	var i := 0
	for ref in u["boarding"]:
		if not is_instance_valid(ref):
			continue
		var o: Pedestrian = ref
		if not o.visible or not patrol._active(o) or o.shot_down:
			patrol.take_back(o)                  # unterwegs getroffen
			continue
		var d := TrafficSim.obb_gap(v.pos, v.dir, v.hl, v.hw, Vector2(o.global_position.x, o.global_position.z), Vector2.RIGHT, 0.3, 0.3)
		# Steht er schon so nah an seiner Tür, wie man zu Fuß kommt, ist er drin (sonst wartete der ganze Wagen `BOARD_TIME` auf ihn)
		var there := _nav_point(_door_pos(v, i)) if again or d < B.BOARD_REACH + 1.0 else Vector3.ZERO
		var at_door := d < B.BOARD_REACH + 1.0 and _flat(o.global_position, there) < B.BOARD_AT_DOOR
		if d < B.BOARD_REACH - 1.2 or at_door or (d < B.BOARD_REACH + 3.0 and late) or (away and d < 45.0):
			(u["officers"] as Array).erase(o)
			patrol.reserve.give(o)
			v.crew += 1
			continue
		if late:
			patrol.take_back(o)                  # kommt nicht hin: geht zu Fuß
			on_foot = true
			(u["officers"] as Array).erase(o)
			continue
		if d < B.BOARD_REACH + 0.8 and v.model != TrafficBalance.TEAM_MODEL:
			_open_door(v, i, 0.8)
		if again:
			o.go_to(there, B.BOARD_SPEED)
		rest.append(o)
		i += 1
	u["boarding"] = rest
	if on_foot and level <= 0:
		patrol.dismiss_reinforcements()
	if not rest.is_empty() and _flat(car, _player_pos()) < 32.0 and level > 0 and patrol.last_seen:
		# Er ist wieder da: alle bleiben draußen
		for o in rest:
			patrol.take_back(o)
		u["boarding"] = []
		u["state"] = "arrived"
		u["arr_t"] = _clock
		return
	if not rest.is_empty():
		return
	v.door_open = false
	if v.crew <= 0:
		_leave_empty(u)
	elif bool(u["resume"]) and level > 0 and _traffic().emergency_resume(v, _surround_target()):
		u["state"] = "going"
		u["t0"] = _clock
		u["target"] = last_known
		stats["resumed"] = int(stats.get("resumed", 0)) + 1
	else:
		_drive_home(u)


func _unit_gone(u: Dictionary) -> void:
	units.erase(u)
	if u.has("job") and not (u["job"] as RescueJob).done:
		(u["job"] as RescueJob).abort("wagen")
	var inc: Variant = u.get("incident")
	if inc != null and incidents.has(inc) and String((inc as Dictionary)["state"]) == "sent" and int((inc as Dictionary).get("by", -1)) == int(u.get("serial", -1)):
		(inc as Dictionary)["state"] = "wait"            # der Wagen kam nicht an: später noch einmal
		(inc as Dictionary)["since"] = _clock
	if u.has("marker"):
		Events.send("marker_remove", {"id": u["marker"]})
	for o in u.get("boarding", []):
		if is_instance_valid(o) and _patrol() != null:
			_patrol().take_back(o)                   # der Wagen ist weg (geklaut), während sie einsteigen wollten
	if String(u["role"]) in ["ems", "fire"] and String(u["state"]) != "leaving":
		for c in (u.get("crew", []) as Array):      # ihr Wagen ist weg: sie bleiben stehen, statt sich in Luft aufzulösen
			if is_instance_valid(c):
				(c as Pedestrian).stand_still(false)
				_loose.append({"ped": c, "until": _clock + B.CREW_LOOSE_TIME * 0.5})
		u["crew"] = []
	_crew_home(u)
	var blanket: Variant = u.get("blanket")
	if blanket != null and is_instance_valid(blanket):
		(blanket as Node).queue_free()


var _tow_at := 0.0


## Wer heimfährt und außer Sicht ist, muss nicht erst bis zum Kartenrand: Sonst sammeln sie sich vor Ort.
func _vanish_home(u: Dictionary, v: TrafficVeh, traffic: Node) -> void:
	if _clock - float(u.get("left_t", _clock)) > B.HOME_UNSEEN and _flat(Vector3(v.pos.x, 0.0, v.pos.y), _player_pos()) > B.HOME_FAR \
			and not bool(traffic.sim.seen_fn.call(v.pos)):
		traffic.sim.remove_vehicle(v, "home")


func _tick_units(delta: float) -> void:
	var traffic := _traffic()
	for u in units.duplicate():
		var v: TrafficVeh = u["veh"]
		if traffic == null or v == null or not traffic.sim.vehicles.has(v):
			_unit_gone(u)
			continue
		var role := String(u["role"])
		if role == "patrol" or role == "block":
			_tick_police_unit(u, v, traffic)
		else:
			_tick_crew_unit(u, v, traffic, delta)
	if traffic != null and _clock >= _tow_at:
		_tow_at = _clock + 2.0
		_clear_empties(traffic)


func _door_pos(v: TrafficVeh, k := 0) -> Vector3:
	# gerade Nummern an der Fahrerseite, ungerade an der Beifahrerseite (hinten versetzt, wenn mehr als zwei)
	var sign_side := 1.0 if k % 2 == 0 else -1.0
	var side := Vector2(-v.dir.y, v.dir.x) * sign_side
	var p := v.pos + side * (v.hw + B.CAR_RELEASE_DISTANCE * 0.4) - v.dir * (0.6 + floorf(k * 0.5) * 1.2)
	return Vector3(p.x, 0.0, p.y)


func _tick_police_unit(u: Dictionary, v: TrafficVeh, traffic: Node) -> void:
	var st := String(u["state"])
	var role := String(u["role"])
	if v.state == "wreck" and v.hazard and not u.has("wrecked"):
		# zerstört: sofort von der Karte, und Ersatz darf kommen
		u["wrecked"] = true
		_drop_marker(u)
		if level > 0 and _flat(Vector3(v.pos.x, 0.0, v.pos.y), _player_pos()) < B.RADIO_RANGE:
			_add_heat(B.CAR_DOWN_POINTS)
	if st == "leaving":
		_vanish_home(u, v, traffic)
		return
	_tick_exits(u, v)
	if st == "boarding" or st == "resume":
		if role == "block":
			traffic.keep_block(v)
		_tick_boarding(u, v)
		return
	if st == "empty":
		# Der leere Wagen steht da, wer will, kann ihn nehmen; weit weg und ungesehen räumt ihn jemand ab
		if _clock - float(u["empty_t"]) > B.EMPTY_KEEP and _flat(Vector3(v.pos.x, 0.0, v.pos.y), _player_pos()) > 70.0 \
				and not bool(traffic.sim.seen_fn.call(v.pos)):
			traffic.sim.remove_vehicle(v, "abandoned")
		return
	if st == "going" and role == "patrol" and level > 0 and _clock >= float(u.get("retarget_at", 0.0)):
		u["retarget_at"] = _clock + B.RETARGET_EVERY
		if _flat(u["target"], last_known) > B.RETARGET_MOVE + (B.SURROUND_RADIUS if level >= B.SURROUND_FROM_LEVEL else 0.0) and not v.arrived:
			if traffic.emergency_retarget(v, last_known):
				u["target"] = last_known
				stats["retargets"] = int(stats.get("retargets", 0)) + 1
	if st == "going":
		if v.arrived or v.state == "wreck":
			u["state"] = "arrived"
			u["arr_t"] = _clock
			stats["cars_arrived"] += 1
			Events.send("emergency_arrived", {"kind": "police", "pos": Vector3(v.pos.x, 0.0, v.pos.y)})
			if role == "block":
				traffic.emergency_block(v)
			_unload_officers(u, v)
	if st == "arrived" and v.crew <= 0 and (u.get("exits", []) as Array).is_empty() and not _has_living_crew(u):
		_leave_empty(u)                          # alle gefallen: Der Wagen zählt nicht mehr, sonst käme kein Ersatz (Auftrag 65)
		return
	if role == "patrol" and B.RAM_ENABLED and (st == "going" or st == "arrived"):
		_try_ram(u, v)
	if st == "arrived" and role == "patrol" and u.has("cover_until") and _clock >= float(u["cover_until"]):
		u.erase("cover_until")
		for i in range(u["officers"].size()):
			var cop: Pedestrian = u["officers"][i]
			if is_instance_valid(cop) and not (_patrol() != null and _patrol().chasing):
				cop.go_to(_nav_point(_advance_point(i)), Balance.COP_PATROL_SPEED * 2.2)
	var hot := level > 0 and _clock - _last_seen_t < B.WAVE_SEEN      # solange sie dich sehen, fährt niemand ab, nur um ersetzt zu werden
	if st == "arrived":
		if role == "block":
			traffic.keep_block(v)
			if not hot and _clock - float(u["arr_t"]) > B.BLOCK_STAY:
				_release_unit(u)
		elif not hot and _clock - float(u["arr_t"]) > B.CAR_STAY:
			_release_unit(u)
		elif level > 0 and _clock - float(u["arr_t"]) > B.RESUME_AFTER and ((u.get("exits", []) as Array).is_empty() or u.has("full")) \
				and _flat(Vector3(v.pos.x, 0.0, v.pos.y), last_known) > B.RESUME_DISTANCE \
				and _flat(Vector3(v.pos.x, 0.0, v.pos.y), _player_pos()) > B.RESUME_DISTANCE:
			_begin_boarding(u, true)
	if u.has("line_until") and _clock >= float(u["line_until"]):
		u.erase("line_until")
		for o in u["officers"]:
			if is_instance_valid(o) and (o as Node).has_meta("line"):
				(o as Node).remove_meta("line")
				(o as Node).remove_meta("line_via")
	elif u.has("line_until"):
		_tick_line(u)
	if st == "arrived" and v.door_open and (u.get("exits", []) as Array).is_empty() and _clock - float(u["arr_t"]) > 9.0:
		v.door_open = false


## Rammen (ab `RAM_FROM_LEVEL`): Ein Streifenwagen nahe am fahrenden Spielerauto gibt ihm einen kurzen seitlichen Schubs am Heck
## und einen Schaden über `Vehicle.take_hit`; danach klingt er `RAM_COOLDOWN` Sekunden ab. Kein Zufall.
func _try_ram(u: Dictionary, v: TrafficVeh) -> void:
	if level < B.RAM_FROM_LEVEL or _clock < float(u.get("ram_at", -99.0)) + B.RAM_COOLDOWN:
		return
	var mode: String = game.call("player_mode") if game.has_method("player_mode") else ""
	if mode != "car":
		return
	var cv: Node = game.get("current_vehicle")
	if cv == null or not (cv is RigidBody3D):
		return
	var car := cv as RigidBody3D
	var cpos := car.global_position
	var vpos := Vector3(v.pos.x, cpos.y, v.pos.y)
	if _flat(cpos, vpos) > B.RAM_RANGE or car.linear_velocity.length() < B.RAM_MIN_SPEED:
		return
	u["ram_at"] = _clock
	var side := (cpos - vpos)
	side.y = 0.0
	if side.length() < 0.1:
		return
	side = side.normalized()
	var fwd := -car.global_transform.basis.z
	var rear := cpos - fwd * 1.6 - side * 0.8           # Heck, auf der Seite des Streifenwagens
	car.apply_impulse(side * B.RAM_IMPULSE * car.mass, rear - cpos)
	if car.has_method("take_hit"):
		car.call("take_hit", B.RAM_IMPACT, rear, null)
	stats["rams"] = int(stats.get("rams", 0)) + 1
	Events.send("police_ram", {"pos": rear})


## Deckungspunkt für einen Beamten: hinter dem nächsten Fahrzeug der Einsatzfahrzeuge (eigener Wagen zuerst), von der
## Fahndungsstelle aus gesehen auf der abgewandten Seite, nicht an Gleisen. Gibt `Vector3.INF` zurück, wenn nichts passt.

## Vorrückpunkt für den Beamten Nummer `i` eines Wagens: am letzten bekannten Ort, seitlich versetzt (police5), damit sich
## die Beamten nicht auf einem Punkt stapeln und hintereinander laufen.
func _advance_point(i: int) -> Vector3:
	if not B.SPREAD_ENABLED:
		return last_known
	var off := (float(i) - 1.0) * B.SPREAD_STEP
	return last_known + Vector3(off, 0.0, 0.0)
func cover_point(_from: Vector3, v: TrafficVeh, k := 0) -> Vector3:
	var away := Vector2(v.pos.x - last_known.x, v.pos.y - last_known.z)
	if away.length() < 0.5:
		away = v.dir
	away = away.normalized()
	var side := Vector2(-away.y, away.x)
	# police5: jeder Beamte eines Wagens (Index k) bekommt seinen eigenen Platz hinter der Karosserie, nicht alle denselben Punkt
	var spread := (float(_serial % 3) - 1.0) * 1.3
	if B.SPREAD_ENABLED:
		spread = (float(k) - 1.0) * B.SPREAD_STEP + (float(_serial % 3) - 1.0) * 0.4
	var p := v.pos + away * (v.hl + B.COVER_BEHIND) + side * spread
	var w := Vector3(p.x, 0.0, p.y)
	if _near_rail(w, B.COVER_RAIL_CLEAR):
		w = Vector3(v.pos.x, 0.0, v.pos.y) + Vector3(away.x, 0.0, away.y) * (v.hw + 1.0) - Vector3(side.x, 0.0, side.y) * (v.hw + 1.0)
		if _near_rail(w, B.COVER_RAIL_CLEAR):
			return Vector3.INF
	return w


## Liegt `p` näher als `gap` Meter an einem Gleis der Stadtbahn?
func _near_rail(p: Vector3, gap: float) -> bool:
	if not _rails_read:
		_rails_read = true
		var systems: Dictionary = game.get("systems") if game != null and game.get("systems") != null else {}
		var tram: Node = systems.get("tram")
		if tram != null and tram.has_method("tracks"):
			_rails = tram.call("tracks")
	var q := Vector2(p.x, p.z)
	for t in _rails:
		var pts: PackedVector3Array = t
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var c := Geometry2D.get_closest_point_to_segment(q, a, b)
			if c.distance_to(q) < gap:
				return true
	return false


## Beamte steigen nacheinander aus (`EXIT_STAGGERED`): Der Fahrer zuerst, die übrigen je `EXIT_STAGGER` später, jeder an seiner
## Tür. Sie sitzen anfangs im Wagen (Mitte) und gehen von dort zur Tür; erst dann beginnt der Dienst.
func _tick_exits(u: Dictionary, v: TrafficVeh) -> void:
	var pending: Array = u.get("exits", [])
	if pending.is_empty():
		return
	var rest: Array = []
	for e in pending:
		if _clock < float(e["at"]):
			if _clock > float(e["at"]) - 0.3 and not e.has("door"):
				e["door"] = true
				_open_door(v, int(e["k"]), 1.5)
			rest.append(e)
		elif not _step_out(u, v, int(e["k"])):
			e["at"] = _clock + 1.0               # kein Platz mehr auf der Straße: Er bleibt sitzen und rückt nach, sobald einer fehlt (Auftrag 65)
			u["full"] = true
			rest.append(e)
		else:
			u.erase("full")
	u["exits"] = rest


## Die Tür, an der Nummer `k` aus- oder einsteigt, schwingt auf und fällt nach `hold` Sekunden wieder zu (Auftrag 67, `details/car_panels.gd`).
func _open_door(v: TrafficVeh, k: int, hold: float) -> void:
	var p := _door_pos(v, k)
	var left := (Vector2(p.x, p.z) - v.pos).dot(TrafficNet.right_of(v.dir)) < 0.0
	Events.send("car_door", {"node": v.node, "kinds": [("door_" if k < 2 else "door_r") + ("l" if left else "r")], "hold": hold})


## Der Beamte `k` steigt aus. Gibt false zurück, wenn er warten muss (genug Beamte draußen, Einsatzzug noch nicht nachgebaut).
func _step_out(u: Dictionary, v: TrafficVeh, k: int) -> bool:
	var patrol := _patrol()
	if patrol == null or not patrol.enabled:
		return true
	if v.crew <= 0:
		return true
	var seat := Vector3(v.pos.x, 0.0, v.pos.y)
	var team := bool(u.get("team", false))
	if team:
		seat = _slide_door(v)
	if team and patrol.reserve.stock("einsatzzug") == 0:
		return false                             # der zweite Einsatzzug bleibt im Wagen, solange der erste draußen ist (kein Neubau im Spiel)
	var o := patrol.add_officer_at(seat, String(u["role"]) == "block", mini(int(rule()["officers"]), B.TEAM_LIMIT if team else B.OFFICERS_MAX), "einsatzzug" if team else "beamter")
	if o == null:
		return false
	v.crew -= 1
	u["officers"].append(o)
	stats["officers_out"] += 1
	if team:
		if u.has("line_until"):
			o.set_meta("line", _line_point(u, v, k))
			var way := _around_van(v, seat, o.get_meta("line"))
			if way.size() > 1:
				o.set_meta("line_via", way)
			o.go_to(way[0], B.TEAM_LINE_SPEED)
		return true
	if patrol.chasing:
		return true                              # die Jagd übernimmt (add_officer_at setzt den Weg)
	var goal := _door_pos(v, k)
	if String(u["role"]) == "patrol" and B.COVER_ENABLED and level >= B.COVER_FROM_LEVEL:
		var cp := cover_point(seat, v, k)
		if cp != Vector3.INF:
			goal = cp
			u["cover_until"] = _clock + B.COVER_HOLD
	o.go_to(_nav_point(goal), B.EXIT_WALK)
	return true


## Weg von der Schiebetür zum Platz in der Linie: Liegt der eigene Wagen dazwischen, geht es um Heck oder Bug herum (den kürzeren Weg, wenn
## dort niemand gegen etwas läuft). Der Wagen steht nicht im Wegenetz, ohne diese Punkte liefen sie mitten hindurch.
func _around_van(v: TrafficVeh, from: Vector3, to: Vector3) -> PackedVector3Array:
	var side := TrafficNet.right_of(v.dir) * (v.hw + 0.7)
	var best := PackedVector3Array([to])
	if not _through_van(v, from, to):
		return best
	var best_cost := INF
	for e: float in [1.0, -1.0]:
		var end := v.pos + v.dir * (e * (v.hl + 0.7))
		var way := PackedVector3Array([_nav_point(Vector3(end.x + side.x, 0.0, end.y + side.y))])
		if _through_van(v, way[0], to):
			way.append(_nav_point(Vector3(end.x - side.x, 0.0, end.y - side.y)))
		way.append(to)
		var cost := _flat(from, way[0])
		for i in range(1, way.size()):
			cost += _flat(way[i - 1], way[i]) + (0.0 if _stand_free(way[i - 1]) else 10.0)
		if cost < best_cost:
			best_cost = cost
			best = way
	return best


## Kommt man von der Tür diese Punkte entlang, ohne gegen etwas Festes zu laufen? (Um den Wagen herum zählt erst der Weg danach.)
func _way_free(door: Vector3, way: PackedVector3Array) -> bool:
	if way.size() == 1:
		return _stand_free(_nav_point(door), way[0])
	for i in range(1, way.size()):
		if not _stand_free(way[i - 1], way[i]):
			return false
	return true


## Führt die gerade Strecke durch den Wagen?
func _through_van(v: TrafficVeh, a: Vector3, b: Vector3) -> bool:
	var right := TrafficNet.right_of(v.dir)
	var box := PackedVector2Array()
	for c: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]:
		box.append(v.pos + v.dir * (c.x * (v.hl + 0.2)) + right * (c.y * (v.hw + 0.2)))
	return not Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z)]), box).is_empty()


## Solange die Linie steht: Wer noch um den Wagen herumgeht, bekommt den nächsten Punkt; ohne Verfolgung (sie haben ihn aus den Augen
## verloren und suchen) hält auch die Linie weiter ihre Plätze.
func _tick_line(u: Dictionary) -> void:
	var patrol := _patrol()
	if patrol == null:
		return
	for o: Variant in u["officers"]:
		if not is_instance_valid(o) or not patrol._active(o) or not (o as Pedestrian).has_meta("line"):
			continue
		var p := o as Pedestrian
		if p.has_meta("line_via"):
			var way: PackedVector3Array = p.get_meta("line_via")
			var near := _flat(p.global_position, way[0]) < 1.0
			if near:
				way.remove_at(0)
				if way.size() > 1:
					p.set_meta("line_via", way)
				else:
					p.remove_meta("line_via")
			if near or p.state != Pedestrian.State.ORDER:
				p.go_to(way[0], B.TEAM_LINE_SPEED)
		elif not patrol.chasing:
			patrol.hold_line(p, last_known, false)


## Vor der Schiebetür des Mannschaftswagens (rechte Seite).
func _slide_door(v: TrafficVeh) -> Vector3:
	var p := v.pos + TrafficNet.right_of(v.dir) * (v.hw + 0.55) + v.dir * 0.25
	return Vector3(p.x, 0.0, p.y)


## Platz Nummer `k` in der Linie des Einsatzzugs: quer zur Richtung auf den Täter, ein paar Meter vor dem Wagen. Steht er näher, rückt
## sie an den Wagen heran.
func _line_point(u: Dictionary, v: TrafficVeh, k: int) -> Vector3:
	if not B.TEAM_LINE_FREE:
		return _line_raw(u, v, k, 0.0, 0.0)
	if not u.has("line_pts"):
		u["line_pts"] = _free_line(u, v)
	return u["line_pts"][k]


## Auftrag 63: Die Linie weicht aus, wenn Plätze in einem geparkten Auto, an einer Wand oder im Nichts liegen: erst seitlich, dann näher
## zum Wagen hin. Es gewinnt die Lage mit den wenigsten versperrten Plätzen, bei Gleichstand die nächste an der gewünschten.
func _free_line(u: Dictionary, v: TrafficVeh) -> Array:
	var best: Array = []
	var best_cost := INF
	var door := _slide_door(v)
	for back: float in [0.0, -1.5, -3.0]:
		for side: float in [0.0, 1.25, -1.25, 2.5, -2.5]:
			var pts: Array = []
			var cost := absf(side) * 0.1 + absf(back) * 0.12
			for k in B.TEAM_SIZE:
				var at := _line_raw(u, v, k, side, back)
				if not _stand_free(at) or (k > 0 and (_flat(at, pts[k - 1]) < 0.8 or not _stand_free(pts[k - 1], at))):
					cost += 10.0
				elif not _way_free(door, _around_van(v, door, at)):
					cost += 2.0                  # Tische eines Lokals auf dem Weg dorthin: lieber eine Lage, zu der jeder gerade hinkommt
				pts.append(at)
			if cost < best_cost:
				best_cost = cost
				best = pts
			if best_cost < 2.0:
				break                            # die nächste Lage ohne versperrten Platz reicht
		if best_cost < 2.0:
			break
	# Wer zuerst aussteigt, geht auf den hintersten Platz: So muss niemand an einem vorbei, der schon steht
	best.sort_custom(func(p: Vector3, q: Vector3) -> bool: return _flat(p, door) > _flat(q, door))
	return best


## Passt dort ein stehender Mensch hin, und mit `to` auch auf dem Weg dorthin? Auslagen und Tische vor den Läden stehen nicht im Wegenetz.
func _stand_free(at: Vector3, to := Vector3.INF) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.3
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0.0, 1.0, 0.0))
	q.collision_mask = 1 | 4
	if to != Vector3.INF:
		q.motion = to - at
		return _patrol().get_world_3d().direct_space_state.cast_motion(q)[0] > 0.99
	return _patrol().get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _line_raw(u: Dictionary, v: TrafficVeh, k: int, side: float, back: float) -> Vector3:
	var to: Vector3 = u["line_to"]
	var d := Vector2(to.x - v.pos.x, to.z - v.pos.y)
	var dir := d.normalized() if d.length() > 0.5 else v.dir
	var reach := absf(dir.dot(v.dir)) * v.hl + absf(dir.dot(TrafficNet.right_of(v.dir))) * v.hw
	var p := v.pos + dir * clampf(d.length() - 4.0, reach + 1.2, maxf(reach + B.TEAM_LINE_AHEAD + back, reach + 1.2))
	p += Vector2(-dir.y, dir.x) * ((float(k) - float(B.TEAM_SIZE - 1) * 0.5) * B.TEAM_LINE_STEP + side)
	return _nav_point(Vector3(p.x, 0.0, p.y))


func _unload_officers(u: Dictionary, v: TrafficVeh) -> void:
	var patrol := _patrol()
	if patrol == null or not patrol.enabled:
		return
	if bool(u.get("team", false)):
		# Einsatzzug: Schiebetür auf, einer nach dem anderen heraus, dann eine Linie zum Täter hin
		v.door_open = true
		u["line_until"] = _clock + B.TEAM_LINE_TIME
		u["line_to"] = last_known
		var team_exits: Array = []
		for k in B.TEAM_SIZE:
			team_exits.append({"k": k, "at": _clock + 0.8 + float(k) * B.TEAM_EXIT_STAGGER})
		u["exits"] = team_exits
		return
	if B.EXIT_STAGGERED:
		var exits: Array = []
		for k in B.OFFICERS_PER_CAR:
			exits.append({"k": k, "at": _clock + B.EXIT_FIRST + float(k) * B.EXIT_STAGGER})
		u["exits"] = exits
		return
	for k in B.OFFICERS_PER_CAR:
		var o := patrol.add_officer_at(_door_pos(v, k), String(u["role"]) == "block", B.OFFICERS_MAX)
		if o == null:
			break
		u["officers"].append(o)
		stats["officers_out"] += 1
		if String(u["role"]) == "patrol" and B.COVER_ENABLED and level >= B.COVER_FROM_LEVEL:
			var cp := cover_point(Vector3(v.pos.x, 0.0, v.pos.y), v, k)
			if cp != Vector3.INF:
				o.go_to(_nav_point(cp), Balance.COP_PATROL_SPEED * 2.2)
				u["cover_until"] = _clock + B.COVER_HOLD
				continue
		if String(u["role"]) == "patrol" and not patrol.chasing:
			o.go_to(_nav_point(last_known), Balance.COP_PATROL_SPEED * 2.2)


# ====================================================================================================== Rettungsdienst und Feuerwehr

func _on_burning(d: Dictionary) -> void:
	if not enabled or not B.FIRE_ENABLED:
		return
	_report_fire(d.get("vehicle"))


## Jedes größere Feuer des Systems `carfire` (Gruppe `fires`), auch Müll, Bänke und Busse
func _on_fire(d: Dictionary) -> void:
	if not enabled or not B.FIRE_ENABLED:
		return
	var node: Variant = d.get("node")
	_report_fire(node if node is Node3D and is_instance_valid(node) else d.get("fire"))


func _report_fire(veh: Node) -> void:
	if veh == null:
		return
	for inc in incidents:
		if inc["target"] == veh:
			return
	incidents.append({"kind": "fire", "target": veh, "since": _clock, "delay": B.FIRE_DELAY, "state": "wait"})


func _incident_of(node: Node) -> Dictionary:
	for inc in incidents:
		if inc["target"] == node:
			return inc
	return {}


## Verletzte (am Boden und schwer verletzt oder tot) für den Rettungsdienst vormerken.
func _scan_downed() -> void:
	if not B.EMS_ENABLED:
		return
	for group in ["pedestrians", "clerks", "shoppers"]:
		for n in get_tree().get_nodes_in_group(group):
			var ped := n as Pedestrian
			if ped == null or ped.has_meta("ems_done") or ped.has_meta("crew"):
				continue
			if not (ped.dead or ped.stay_down):
				continue
			if ped.role == "dealer" or not _incident_of(ped).is_empty():
				continue
			incidents.append({"kind": "ems", "target": ped, "since": _clock, "delay": _ems_rng.randf_range(B.EMS_DELAY_MIN, B.EMS_DELAY_MAX), "state": "wait"})


## Einen Verletzten sofort melden (Testmenü, Prüfungen): der Wagen fährt nach `delay` Sekunden los.
func report_injured(ped: Pedestrian, delay := 0.0) -> Dictionary:
	var inc := _incident_of(ped)
	if inc.is_empty():
		inc = {"kind": "ems", "target": ped, "since": _clock, "delay": delay, "state": "wait"}
		incidents.append(inc)
	else:
		inc["delay"] = delay
	return inc


func _tick_incidents() -> void:
	var traffic := _traffic()
	for inc in incidents.duplicate():
		var target: Variant = inc["target"]
		if not is_instance_valid(target):
			var left: Variant = inc.get("blanket")          # die Decke eines weggeräumten Toten blieb sonst liegen (Auftrag 65)
			if left != null and is_instance_valid(left):
				(left as Node).queue_free()
			incidents.erase(inc)
			continue
		var st := String(inc["state"])
		if inc.has("blanket") and target is Pedestrian:
			(target as Pedestrian).state_time = 0.0        # zugedeckt: Er blendet sich nicht von selbst aus, solange noch ein Wagen kommt
		if st == "wait" and inc.has("tries") and target is Pedestrian and not (target as Pedestrian).dead:
			if not (target as Pedestrian).state in DOWNED:
				incidents.erase(inc)                         # steht wieder: Es muss niemand mehr kommen
				continue
			(target as Pedestrian).state_time = 0.0        # der erste Wagen musste abbrechen: Er bleibt liegen, bis der nächste kommt
		if st == "wait":
			if _clock - float(inc["since"]) > B.EMS_FORGET + float(inc["delay"]):
				incidents.erase(inc)
				continue
			if _clock - float(inc["since"]) < float(inc["delay"]) or traffic == null:
				continue
			var kind := String(inc["kind"])
			if inc.has("collect") and _clock - float(inc["since"]) > RescueB.COLLECT_WAIT:
				inc["state"] = "covered"               # es kommt niemand durch
				inc["remove_at"] = 0.0
				continue
			if kind == "fire" and (target as Node).get("burning") != true and FireTarget.of(target).is_out():
				incidents.erase(inc)                 # brennt nicht mehr
				continue
			if kind == "ems" and not inc.has("collect") and (target as Pedestrian).get_meta("ems_done", false):
				incidents.erase(inc)
				continue
			if _count_crew_units(kind) >= (B.EMS_MAX if kind == "ems" else B.FIRE_TRUCKS_MAX):
				continue
			if _rescue_near() >= B.EMS_MAX:
				continue                         # die vorigen sind noch nicht weg (vorher standen im Dauerkampf bis zu elf da)
			if level > 0 and level < 5 and _rescue_near() >= 1:
				continue                         # während einer Fahndung nur ein Wagen auf einmal, sonst fehlt der Platz für die Streifen (Auftrag 65)
			_send_crew_unit(inc, kind, traffic)
		elif st == "covered":
			_tick_covered(inc)


func _count_crew_units(kind: String) -> int:
	var n := 0
	for u in units:
		if String(u["role"]) == kind and String(u["state"]) != "leaving":
			n += 1
	return n


func _send_crew_unit(inc: Dictionary, kind: String, traffic: Node) -> void:
	var node: Node3D = inc["target"]
	var veh_kind := "ambulance" if kind == "ems" else "fire"
	_serial += 1
	var v: TrafficVeh = traffic.emergency_dispatch(veh_kind, node.global_position, {"job": _serial})
	if v == null:
		inc["since"] = float(inc["since"]) + 4.0           # später noch einmal
		return
	inc["state"] = "sent"
	inc["by"] = _serial                                  # nur dieser Wagen darf den Fall zurückgeben (der vorige fährt vielleicht noch weg)
	var u := {"serial": _serial, "role": kind, "veh": v, "state": "going", "t0": _clock, "target": node.global_position, "incident": inc, "crew": [], "treat": 0.0}
	units.append(u)
	if kind == "ems":
		stats["ems_sent"] += 1
	Events.send("emergency_dispatched", {"kind": veh_kind, "pos": node.global_position})


func _tick_crew_unit(u: Dictionary, v: TrafficVeh, traffic: Node, delta: float) -> void:
	var st := String(u["state"])
	var inc: Dictionary = u["incident"]
	var target: Variant = inc["target"]
	var tvalid := is_instance_valid(target)
	match st:
		"going":
			if v.arrived or v.state == "wreck" or _clock - float(u["t0"]) > 150.0:
				if tvalid and target is Pedestrian and (target as Pedestrian).state == Pedestrian.State.RAGDOLL and v.arrived \
						and _clock - float(u.get_or_add("t_here", _clock)) < RescueB.WAIT_LAID:
					return                                       # er fällt noch: aussteigen, sobald er liegt
				if tvalid and v.arrived and String(u["role"]) == "fire" and _clock - float(u.get_or_add("t_here", _clock)) < RescueB.WAIT_BLAST:
					if FireTarget.of(target).threatens(Vector3(v.pos.x, 0.0, v.pos.y), v.hl + RescueB.CREW_REACH):
						u["t_threat"] = _clock
				if _clock - float(u.get("t_threat", -INF)) < RescueB.AFTER_BLAST:
					return                                       # es geht gleich hoch: So lange bleiben sie im Wagen
				Events.send("emergency_arrived", {"kind": "ambulance" if String(u["role"]) == "ems" else "fire", "pos": Vector3(v.pos.x, 0.0, v.pos.y)})
				_unload_crew(u, v)
				u["state"] = "job" if _start_job(u, v, target) else "walk"
				u["t_state"] = _clock
		"job":                                              # der ausgespielte Einsatz (Auftrag 66, `scripts/rescue/`)
			(u["job"] as RescueJob).tick(delta)
			if (u["job"] as RescueJob).done and String(u["state"]) == "job":
				_crew_return(u)
		"walk":
			if not tvalid:
				_crew_return(u)
				return
			var reach := B.EMS_REACH if String(u["role"]) == "ems" else B.FIRE_REACH
			var all_near := true
			for c in u["crew"]:
				if is_instance_valid(c) and _flat((c as Node3D).global_position, (target as Node3D).global_position) > reach:
					all_near = false
			if all_near or _clock - float(u["t_state"]) > B.EMS_WALK_TIMEOUT:
				u["state"] = "treat"
				u["treat"] = 0.0
				for c in u["crew"]:
					if is_instance_valid(c):
						var cp := c as Pedestrian
						cp.stand_still(false)
						cp.look_yaw = cp.yaw_to((target as Node3D).global_position)
		"treat":
			if not tvalid:
				_crew_return(u)
				return
			u["treat"] = float(u["treat"]) + delta
			var need := B.EMS_TREAT_TIME if String(u["role"]) == "ems" else B.FIRE_TREAT_TIME
			if float(u["treat"]) >= need:
				_finish_treatment(u, inc, target)
				_crew_return(u)
		"return":
			var near := true
			for c in u["crew"]:
				if is_instance_valid(c) and _flat((c as Node3D).global_position, Vector3(v.pos.x, 0.0, v.pos.y)) > 3.2:
					near = false
			if near or _clock - float(u["t_state"]) > B.EMS_RETURN_TIMEOUT:
				v.crew += (u["crew"] as Array).size()
				_crew_home(u)
				traffic.emergency_release(v)
				u["state"] = "leaving"
				u["left_t"] = _clock
		"leaving":
			_vanish_home(u, v, traffic)


## Was steht an? Tote zudecken oder abholen, schwer Verletzte ins Krankenhaus, die übrigen verbinden und aufhelfen.
func _plan_for(inc: Dictionary, ped: Pedestrian) -> String:
	if bool(inc.get("collect", false)):
		return "collect"
	if ped.dead or ped.state == Pedestrian.State.DEAD:
		return "cover"
	if ped.health < Balance.PED_HEALTH * RescueB.REVIVE_BELOW:
		return "revive"
	if ped.shot_down or ped.bleeding or ped.wound_count >= 2:
		return "transport"
	return "patch"


## Den Einsatz richtig ausspielen, wenn der Spieler nah genug ist, um ihn zu sehen, und der Verletzte erreichbar liegt. Sonst bleibt es beim kurzen
## Ablauf (hinlaufen, kurz behandeln, zurück).
func _start_job(u: Dictionary, v: TrafficVeh, target: Variant) -> bool:
	if not RescueB.ENABLED or v.state == "wreck" or not RescueCar.known(v.model) or (u["crew"] as Array).size() < 2:
		return false
	if String(u["role"]) == "fire":
		return _start_fire_job(u, v, target)
	var ped := target as Pedestrian if is_instance_valid(target) else null
	if ped == null or not ped.state in [Pedestrian.State.KO, Pedestrian.State.DEAD] or ped.climber != null:
		return false
	var at := Vector3(v.pos.x, 0.0, v.pos.y)
	if _flat(ped.global_position, _player_pos()) > RescueB.FULL_RANGE or _flat(ped.global_position, at) > RescueB.SPOT_MAX_AWAY \
			or absf(ped.global_position.y) > RescueB.LEVEL_MAX:
		return false
	_begin_job(u, v, {"kind": "ems", "plan": _plan_for(u["incident"], ped), "patient": ped, "sheet": u["incident"].get("blanket")})
	return not (u["job"] as RescueJob).done or u["incident"].has("blanket")


## Löschen mit Schlauch oder Feuerlöscher. Was gebraucht wird und wo die Mannschaft steht, entscheidet `RescueFire`.
func _start_fire_job(u: Dictionary, v: TrafficVeh, target: Variant) -> bool:
	var node := target as Node3D if is_instance_valid(target) else null
	if node == null or _flat(node.global_position, _player_pos()) > RescueB.FULL_RANGE \
			or _flat(node.global_position, Vector3(v.pos.x, 0.0, v.pos.y)) > RescueB.HOSE_MAX or absf(node.global_position.y) > RescueB.LEVEL_MAX:
		return false
	if FireTarget.of(node).is_out():
		return false                                  # schon aus: der kurze Ablauf schickt sie gleich wieder heim
	_begin_job(u, v, {"kind": "fire", "plan": "hose", "fire": node})
	return not (u["job"] as RescueJob).done


func _begin_job(u: Dictionary, v: TrafficVeh, o: Dictionary) -> void:
	var veh_ref := v
	var j := RescueJob.new()
	u["job"] = j
	stats["jobs"] = int(stats.get("jobs", 0)) + 1
	j.happened.connect(_on_job.bind(u))
	o.merge({"world": game, "model": v.model, "hl": v.hl, "hw": v.hw, "crew": u["crew"],
			"car_xf": func() -> Transform3D: return Transform3D(Basis(Vector3.UP, atan2(-veh_ref.dir.x, -veh_ref.dir.y)), Vector3(veh_ref.pos.x, 0.0, veh_ref.pos.y)),
			"car_node": func() -> Node3D: return veh_ref.node if veh_ref.node != null and is_instance_valid(veh_ref.node) else null})
	j.setup(o)


## Zwischenstände und Ende eines ausgespielten Einsatzes
func _on_job(what: String, j: RescueJob, u: Dictionary) -> void:
	var inc: Dictionary = u["incident"]
	var ped: Pedestrian = j.patient.ped if j.patient != null and is_instance_valid(j.patient.ped) else null
	match what:
		"revived":
			if ped != null:
				revive(ped)
			incidents.erase(inc)
		"covered":
			inc["state"] = "covered"
			inc["blanket"] = j.take_sheet()
			inc["covered_at"] = _clock
			inc["remove_at"] = _clock + RescueB.JOB_TIMEOUT         # frühestens, wenn sie abfahren (`done`)
			stats["covered"] += 1
		"loaded":
			var left: Variant = inc.get("blanket")
			if left != null and is_instance_valid(left):
				(left as Node).queue_free()
			incidents.erase(inc)
			if ped != null:
				stats["removed" if ped.dead else "transported"] = int(stats.get("removed" if ped.dead else "transported", 0)) + 1
				Events.send("ped_transported", {"ped": ped, "pos": j.frame("rear").origin, "dead": ped.dead})
				ped.call("_fade_and_respawn")         # an anderer Stelle steht eine neue Person
		"done":
			if String(u["role"]) == "fire":
				stats["fires_out"] += 1
				incidents.erase(inc)
			if String(inc["state"]) == "covered":
				inc["remove_at"] = maxf(float(inc.get("covered_at", _clock)) + B.EMS_REMOVE_AFTER, _clock)     # gezählt ab dem Zudecken, aber erst fahren sie ab
			for c in u["crew"]:
				if is_instance_valid(c):
					(c as Pedestrian).stand_still(false)
			var v: TrafficVeh = u["veh"]
			v.crew += (u["crew"] as Array).size()
			_crew_home(u)
			if _traffic() != null:
				_traffic().emergency_release(v)
			u["state"] = "leaving"
			u["left_t"] = _clock
		_:
			if not what.begins_with("aborted"):
				return
			stats["aborted"] = int(stats.get("aborted", 0)) + 1
			if j.aborted == "platz" and not inc.has("blanket"):
				return                                       # zu eng für das ganze Programm: Der kurze Ablauf übernimmt
			if String(u["role"]) == "fire":
				if is_instance_valid(inc["target"]) and not FireTarget.of(inc["target"]).is_out() and int(inc.get("tries", 0)) < RescueB.TRIES_MAX:
					inc["tries"] = int(inc.get("tries", 0)) + 1
					inc["state"] = "wait"
					inc["since"] = _clock
					inc["delay"] = RescueB.RETRY_AFTER
					return
				incidents.erase(inc)                     # flammt es wieder auf, meldet es sich neu (`fire_started`)
				return
			if String(inc["state"]) == "sent" and incidents.has(inc):
				inc["tries"] = int(inc.get("tries", 0)) + 1
				if inc.has("blanket"):
					inc["state"] = "covered"             # Abholen ging nicht: Er verschwindet, wenn niemand hinsieht
					inc["remove_at"] = _clock + (0.0 if int(inc["tries"]) > 1 else B.EMS_REMOVE_AFTER)
				elif int(inc["tries"]) >= RescueB.TRIES_MAX:
					incidents.erase(inc)
					if ped != null:
						ped.set_meta("ems_done", true)
				else:
					inc["state"] = "wait"
					inc["since"] = _clock
					inc["delay"] = RescueB.RETRY_AFTER


func _crew_return(u: Dictionary) -> void:
	var v: TrafficVeh = u["veh"]
	u["state"] = "return"
	u["t_state"] = _clock
	for c in u["crew"]:
		if is_instance_valid(c):
			(c as Pedestrian).go_to(_nav_point(Vector3(v.pos.x, 0.0, v.pos.y)), 2.4)


func _unload_crew(u: Dictionary, v: TrafficVeh) -> void:
	var ems := String(u["role"]) == "ems"
	var count := B.EMS_CREW if ems else B.FIRE_CREW
	var inc: Dictionary = u["incident"]
	var target: Variant = inc["target"]
	var goal := (target as Node3D).global_position if is_instance_valid(target) else Vector3(v.pos.x, 0.0, v.pos.y)
	var patrol := _patrol()
	if patrol == null or patrol.reserve == null or game.get("peds") == null:
		return
	v.crew = maxi(v.crew - count, 0)
	for k in count:
		var c := patrol.reserve.take("sanitaeter" if ems else "feuerwehr", _nav_point(_door_pos(v, k)))
		var off := Vector3(0.7 * (1.0 if k == 0 else -1.0), 0.0, 0.5)
		var spot := goal + off if ems else goal + Vector3(3.2 * (1.0 if k == 0 else -1.0), 0.0, 1.5)
		c.go_to(_nav_point(spot), 2.8)
		u["crew"].append(c)


## Warnweste (orange, Feuerwehr rot) und Schrift vorn und hinten.
func _dress_crew(c: Pedestrian, ems: bool) -> void:
	c.set_meta("crew", true)
	c.curious = false
	TeamKit.dress_crew(c, ems)


func _finish_treatment(u: Dictionary, inc: Dictionary, target: Variant) -> void:
	if String(u["role"]) == "fire":
		var veh: Node = target as Node
		var f := FireTarget.of(veh) if veh is Node3D else null
		if f != null and f.blaze:
			if not f.is_out():
				f.douse(f.aim(), 1000.0, "water", null)
			stats["fires_out"] += 1
		elif veh != null and veh.has_method("_extinguish"):
			veh.call("_extinguish")
			veh.set("_fire_t", 1.0e9)            # sonst zündet das Wrack gleich wieder
			stats["fires_out"] += 1
		incidents.erase(inc)
		return
	var ped := target as Pedestrian
	if ped == null:
		return
	ped.set_meta("ems_done", true)
	if ped.dead or ped.state == Pedestrian.State.DEAD:
		_cover(inc, ped)
	else:
		revive(ped)
		incidents.erase(inc)


## Belebt einen Verletzten (nicht Tote): er steht auf und ist wieder ein Passant.
func revive(ped: Pedestrian) -> void:
	if not is_instance_valid(ped) or ped.dead:
		return
	ped.stay_down = false
	ped.wounded = false
	ped.knocked_out = false
	ped.shot_down = false
	ped.health = Balance.PED_HEALTH * B.EMS_REVIVE_HEALTH
	ped.can_get_up_always = true
	if ped.state == Pedestrian.State.KO:
		ped.call("_begin_getup")
	stats["revived"] += 1
	Events.send("ped_revived", {"ped": ped})


func _cover(inc: Dictionary, ped: Pedestrian) -> void:
	var at := Transform3D(Basis(Vector3.UP, ped.look_yaw), ped.global_position)
	var blanket := RescueCloth.over(ped, at)
	game.add_child(blanket)
	blanket.global_transform = at
	inc["state"] = "covered"
	inc["blanket"] = blanket
	inc["remove_at"] = _clock + B.EMS_REMOVE_AFTER
	stats["covered"] += 1


func _tick_covered(inc: Dictionary) -> void:
	var ped: Pedestrian = inc["target"]
	var blanket: Variant = inc.get("blanket")
	if not is_instance_valid(ped) or not (ped.dead or ped.state == Pedestrian.State.DEAD):
		if blanket != null and is_instance_valid(blanket):
			(blanket as Node).queue_free()
		incidents.erase(inc)
		return
	ped.state_time = 0.0
	if _clock >= float(inc["remove_at"]) and not inc.has("collect") and collect_dead and _flat(ped.global_position, _player_pos()) < RescueB.FULL_RANGE:
		inc["collect"] = true                         # der Spieler ist in der Nähe: ein Wagen holt ihn ab, statt dass er verschwindet
		inc["state"] = "wait"
		inc["since"] = _clock
		inc["delay"] = 0.0
		return
	if _clock >= float(inc["remove_at"]):
		if blanket != null and is_instance_valid(blanket):
			(blanket as Node).queue_free()
		ped.call("_fade_and_respawn")             # weggeräumt: an anderer Stelle steht eine neue Person
		stats["removed"] += 1
		incidents.erase(inc)


# ====================================================================================================== Takt

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	_clock += delta
	_tick_witnesses(delta)
	_tick_level(delta)
	_sync_hud()
	_tick_response(delta)
	_tick_units(delta)
	_ems_t -= delta
	if _ems_t <= 0.0:
		_ems_t = B.EMS_SCAN
		_scan_downed()
		_tick_loose()
	_tick_incidents()


## Gibt die Lage (Stufe, erkannt, gesucht) an die Anzeige. Aufruf bei jedem Stufenwechsel und jedem Physik-Schritt, billig bei
## Unverändertem (die Anzeige merkt sich die letzte Lage).
func _sync_hud() -> void:
	if hud != null:
		hud.set_state(level, recognized, level > 0 and not recognized)


func _process(_delta: float) -> void:
	if not enabled or hud == null:
		return
	_sync_hud()
	hud.visible = game.get("hud") == null or game.hud.fade_rect.color.a < 0.5          # Auftrag 56: nicht über der Schwarzblende
	hud.show_arrow = false
	if level >= B.ARROW_FROM_LEVEL:
		var pl := _player_pos()
		var best := INF
		for p in _police_points():
			var d := _flat(p, pl)
			if d < best and d > B.ARROW_NEAR:
				best = d
				hud.target = p + Vector3(0.0, 1.0, 0.0)
				hud.show_arrow = true


## Orte aller Beamten und Streifenwagen (für den Pfeil).
func _police_points() -> Array:
	var out: Array = []
	var patrol := _patrol()
	if patrol != null:
		for o in patrol.all_cops():
			if patrol._active(o):
				out.append(o.global_position)
	for u in units:
		var v: TrafficVeh = u["veh"]
		if v != null and _is_on_duty(u):
			out.append(Vector3(v.pos.x, 0.0, v.pos.y))
	return out


# ====================================================================================================== Testmenü

func _on_cheats_collect(d: Dictionary) -> void:
	var add: Callable = d.get("add", Callable())
	if not add.is_valid() or not enabled:
		return
	for n in range(0, 6):
		var lv: int = n
		add.call("Fahndung", "Fahndung %d" % lv, func() -> String:
			set_level(lv)
			return "Fahndung aus" if lv == 0 else "Fahndungsstufe %d" % lv)
	add.call("Fahndung", "Streifenwagen rufen", func() -> String:
		var u := dispatch_patrol_car(_player_pos())
		return "Streifenwagen unterwegs" if not u.is_empty() else "Kein Platz für einen Wagen")
	add.call("Fahndung", "Mannschaftswagen rufen", func() -> String:
		var u := dispatch_patrol_car(_player_pos(), true)
		return "Mannschaftswagen unterwegs" if not u.is_empty() else "Kein Platz für einen Wagen")
	add.call("Fahndung", "Streifenwagen zum Fahren", func() -> String:
		return _give_car("limousine"))
	add.call("Fahndung", "Mannschaftswagen zum Fahren", func() -> String:
		return _give_car(TrafficBalance.TEAM_MODEL))
	add.call("Fahndung", "Rettungswagen rufen", func() -> String:
		var ped := spawn_injured_near(_player_pos())
		if ped == null:
			return "Niemand in der Nähe"
		report_injured(ped, 0.0)
		return "Ein Passant liegt verletzt, der Rettungswagen kommt")


## Testmenü: ein leerer Polizeiwagen steht vor dem Spieler (fahrbar, mit Blaulicht auf L und Sirene auf K).
func _give_car(model: String) -> String:
	var traffic := _traffic()
	if traffic == null or not game.has_method("spawn_vehicle"):
		return "Geht gerade nicht"
	var pl: Node3D = game.get("player")
	var fwd := -pl.global_transform.basis.z
	var at := pl.global_position + Vector3(fwd.x, 0.0, fwd.z).normalized() * 6.0
	var car: Node3D = game.spawn_vehicle(model, TrafficBalance.EM_PAINT["police"], Transform3D(Basis(Vector3.UP, pl.rotation.y + PI * 0.5), at))
	traffic.stolen.attach(car, "police")
	return "Der Wagen steht vor dir"


## Legt den nächsten Passanten im Umkreis von 50 m schwer verletzt hin (Testmenü, Prüfungen). Gibt ihn zurück oder null.
func spawn_injured_near(pos: Vector3) -> Pedestrian:
	var best: Pedestrian = null
	var best_d := 50.0
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.dead or ped.role != "civil" or ped.has_meta("crew") or ped.state in DOWNED or ped.is_protected():
			continue
		var d := _flat(ped.global_position, pos)
		if d < best_d:
			best_d = d
			best = ped
	if best == null:
		return null
	best.stay_down = true
	best.wounded = true
	best.health = Balance.PED_HEALTH * 0.2
	best.start_ragdoll(Vector3(0.0, 0.5, 0.0))
	return best


# ====================================================================================================== Spielstand

func _save() -> Dictionary:
	return {"heat": heat, "last_known": [last_known.x, last_known.y, last_known.z], "description": description.duplicate(),
		"stats": stats.duplicate()}


func _load(d: Dictionary) -> void:
	var lk: Array = d.get("last_known", [0.0, 0.0, 0.0])
	last_known = Vector3(float(lk[0]), float(lk[1]), float(lk[2])) if lk.size() >= 3 else Vector3.ZERO
	description = (d.get("description", {}) as Dictionary).duplicate()
	if not (description.has("key") and description.has("text")):      # Auftrag 56: aus einer kaputten Datei
		description = {}
	var st: Dictionary = d.get("stats", {})
	for k in stats:
		stats[k] = int(st.get(k, stats[k]))
	heat = clampf(float(d.get("heat", 0.0)), 0.0, B.HEAT_MAX)
	level = level_for(heat)                  # alte Stände kennen nur den Wert: Sterne und Lagestufe folgen daraus
	stage = stage_for(heat)
	_wave_left = int(rule()["cars"])
	_wave_at = -1.0
	_next_car_at = _clock + B.FIRST_CAR_DELAY
	_last_seen_t = _clock


func _reset() -> void:
	if ride_stop != null:
		ride_stop.stop()
	heat = 0.0
	level = 0
	stage = 0
	_wave_left = 0
	_wave_at = -1.0
	_known_cases.clear()
	_counted_at.clear()
	_robbery_t = -99.0
	_bearings.clear()
	description = {}
	witnesses.clear()
	for u in units.duplicate():
		if u["veh"] != null and _traffic() != null:
			_traffic().emergency_release(u["veh"])
		_unit_gone(u)
	units.clear()
	for inc in incidents:
		var b: Variant = inc.get("blanket")
		if b != null and is_instance_valid(b):
			(b as Node).queue_free()
	incidents.clear()
	_cooldown.clear()
	_in_shop = false
	for k in stats:
		stats[k] = 0
