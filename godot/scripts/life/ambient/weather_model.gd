extends RefCounted
## Das Wetter als reine Rechnung (Auftrag 55, Strang `life`), ohne Szenenbaum: Tagesplan aus dem Weltsamen und dem Spieltag,
## weiche Übergänge (`values` laufen auf die Zielwerte des Zustands zu), nasser Boden und Pfützen, Blitz und Donner.
## Dieselbe Eingabe ergibt dasselbe Wetter: Zufall nur aus eigenen Generatoren mit Samen aus (Welt, Tag), nie global.
##
## Aufruf: `step(day, hour, dt)` jedes Bild (dt in echten Sekunden). Ergebnis in `values`, `wet`, `puddle`, `flash`, `state`.
## Signale: `state_changed(old, new)`, `lightning(strength)`, `thunder(distance_factor)` (0 nah, 1 fern; der Ton kommt später).

const B := preload("res://scripts/life/ambient/life_balance.gd")

signal state_changed(old_state: String, new_state: String)
signal lightning(strength: float)
signal thunder(distance_factor: float)

var world_seed := 0
var state := "clear"                       # aktueller Zielzustand (aus dem Plan oder erzwungen)
var forced := ""                           # von außen erzwungen (Testmenü, Startangabe); "" = Plan
var values := {"cloud": 0.0, "rain": 0.0, "fog": 0.0, "wind": 0.1, "dark": 0.0, "storm": 0.0}
var wet := 0.0                             # Boden nass, 0 bis 1
var puddle := 0.0                          # Pfützen, 0 bis 1
var flash := 0.0                           # Blitzhelligkeit, klingt schnell ab
var wind_gust := 0.0                       # Böen: Wind × Schwankung
var time := 0.0                            # eigene Uhr (Sekunden), für Böen
var lightning_count := 0
var thunder_count := 0

var _rng := RandomNumberGenerator.new()     # Blitze: Abstände und Entfernung
var _bolt_timer := 5.0
var _flicker: Array = []                    # Nachblitze: [Sekunden bis zum Aufleuchten, Stärke]
var _thunder_queue: Array = []              # [Sekunden bis zum Donner, Entfernung 0..1]
var _plan_cache := {}


func setup(seed_value: int) -> void:
	world_seed = seed_value
	_rng.seed = seed_value + B.WEATHER_SEED
	_plan_cache.clear()


# ------------------------------------------------------------------------------------------------ Plan

## Tagesplan: Liste [Stunde, Zustand], die erste Stunde ist 0.0. Fester Zufall aus (Welt, Tag).
func plan_for_day(day: int) -> Array:
	if _plan_cache.has(day):
		return _plan_cache[day]
	var plan := _make_plan(day)
	_plan_cache[day] = plan
	return plan


func _day_rng(day: int, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = absi((world_seed * 1000003 + day * 7919 + B.WEATHER_SEED * 31 + salt * 104729) % 2147483647) + 1
	r.randf()
	r.randf()
	return r


func _pick_weighted(r: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var roll := r.randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return String(k)
	return String(weights.keys()[0])


func _make_plan(day: int) -> Array:
	var r := _day_rng(day, 1)
	var start := _pick_weighted(r, {"clear": B.START_WEIGHTS["clear"], "cloudy": B.START_WEIGHTS["cloudy"], "drizzle": B.START_WEIGHTS["drizzle"]})
	# Das Wetter hält sich über die Mitternacht: meist geht der Tag mit dem Zustand los, mit dem der Vortag (sein wirklicher Plan)
	# aufgehört hat. Die Kette bricht von selbst ab (nur in 60 % der Fälle schaut ein Tag auf den Vortag zurück).
	if r.randf() < 0.6:
		var prev := plan_for_day(day - 1)
		var last := String((prev[prev.size() - 1] as Array)[1])
		if last != "fog":
			start = last
	var plan: Array = [[0.0, start]]
	var h := 0.0
	var cur := start
	var fog_day := _day_rng(day, 2).randf() < B.FOG_CHANCE_DAY
	var fog_from := _day_rng(day, 3).randf_range(B.FOG_HOURS[0], B.FOG_HOURS[0] + 1.5)
	var fog_to := _day_rng(day, 4).randf_range(B.FOG_HOURS[1] - 1.0, B.FOG_HOURS[1])
	var fog_done := not fog_day
	while h < 24.0:
		var span := r.randf_range(B.SEGMENT_HOURS_MIN, B.SEGMENT_HOURS_MAX)
		if cur == "storm":
			span = minf(span, B.STORM_HOURS_MAX)
		h += span
		if h >= 24.0:
			break
		if not fog_done and h > fog_from:
			# Nebelstunden am Morgen: der Plan wird an dieser Stelle durch Nebel unterbrochen
			plan.append([fog_from, "fog"])
			plan.append([fog_to, cur if cur != "storm" else "cloudy"])
			fog_done = true
			h = maxf(h, fog_to + 0.5)
			if h >= 24.0:
				break
		var nxt := _pick_weighted(r, B.NEXT_WEIGHTS[cur])
		plan.append([h, nxt])
		cur = nxt
	if not fog_done and fog_from < 24.0:
		pass        # Nebel nur, wenn der Tag lang genug ist; sonst fällt er aus (kommt nie vor: fog_from < 6)
	return plan


## Zustand laut Plan zu Tag und Stunde.
func planned_state(day: int, hour: float) -> String:
	var plan := plan_for_day(day)
	var cur := String((plan[0] as Array)[1])
	for seg in plan:
		if hour >= float((seg as Array)[0]):
			cur = String((seg as Array)[1])
		else:
			break
	return cur


## Erzwingt einen Zustand (`""` = wieder nach Plan). Die Werte laufen weich dorthin.
func force(new_state: String) -> void:
	forced = new_state if B.STATES.has(new_state) else ""


## Springt sofort auf den Zielzustand (für Startangabe und Prüfungen), ohne Übergang.
func snap() -> void:
	var tgt: Dictionary = B.TARGETS[state]
	for k in values:
		values[k] = float(tgt[k])
	wet = clampf(float(values["rain"]) * 0.9 + 0.1, 0.0, 1.0) if float(values["rain"]) > 0.05 else wet
	puddle = float(values["rain"]) if float(values["rain"]) > 0.25 else puddle


# ------------------------------------------------------------------------------------------------ Schritt

func step(day: int, hour: float, dt: float) -> void:
	time += dt
	var want := forced if forced != "" else planned_state(day, hour)
	if want != state:
		var old := state
		state = want
		state_changed.emit(old, state)
	var tgt: Dictionary = B.TARGETS[state]
	for k in values:
		var secs := B.RAIN_RISE_SECONDS if k == "rain" else B.TRANSITION_SECONDS
		if k == "storm":
			secs = 12.0                                  # Gewitterlage geht schneller an und aus (Blitze nur, solange es gewittert)
		values[k] = move_toward(float(values[k]), float(tgt[k]), dt / secs)
	var rain := float(values["rain"])
	# Boden: nass bei Regen, trocknet langsam; Pfützen später und noch langsamer
	if rain > 0.08:
		var wet_goal := clampf(0.35 + rain * 0.65, 0.0, 1.0)
		# bei nachlassendem Regen trocknet es langsam, nicht so schnell, wie es nass wurde
		wet = move_toward(wet, wet_goal, dt / (B.WET_UP_SECONDS if wet_goal > wet else B.WET_DOWN_SECONDS))
	else:
		wet = move_toward(wet, float(values["fog"]) * 0.25, dt / B.WET_DOWN_SECONDS)
	if rain > 0.25:
		puddle = move_toward(puddle, clampf(rain, 0.0, 1.0), dt / B.PUDDLE_UP_SECONDS)
	else:
		puddle = move_toward(puddle, 0.0, dt / B.PUDDLE_DOWN_SECONDS)
	wind_gust = float(values["wind"]) * (0.65 + 0.35 * sin(time * TAU / B.WIND_GUST_PERIOD) + 0.2 * sin(time * 2.7))
	wind_gust = clampf(wind_gust, 0.0, 1.0)
	_step_lightning(dt)


func _step_lightning(dt: float) -> void:
	flash = maxf(0.0, flash - dt * B.FLASH_FADE)
	# Donner kommt mit Verspätung nach dem Blitz
	var i := 0
	while i < _thunder_queue.size():
		var q: Array = _thunder_queue[i]
		q[0] = float(q[0]) - dt
		if float(q[0]) <= 0.0:
			thunder_count += 1
			thunder.emit(float(q[1]))
			_thunder_queue.remove_at(i)
		else:
			i += 1
	var j := 0
	while j < _flicker.size():
		var f: Array = _flicker[j]
		f[0] = float(f[0]) - dt
		if float(f[0]) <= 0.0:
			flash = maxf(flash, float(f[1]))
			lightning.emit(float(f[1]))
			_flicker.remove_at(j)
		else:
			j += 1
	if not B.LIGHTNING_ENABLED or float(values["storm"]) < B.LIGHTNING_MIN_STORM:
		return
	_bolt_timer -= dt
	if _bolt_timer > 0.0:
		return
	_bolt_timer = _rng.randf_range(B.LIGHTNING_MIN_GAP, B.LIGHTNING_MAX_GAP)
	strike()


## Ein Blitz jetzt (auch vom Testmenü): Aufleuchten, oft ein Nachblitz, Donner nach Entfernung.
func strike(distance := -1.0) -> void:
	var dist := distance if distance >= 0.0 else _rng.randf()
	var strength := lerpf(1.0, 0.45, dist)
	flash = maxf(flash, strength)
	lightning_count += 1
	lightning.emit(strength)
	if _rng.randf() < B.DOUBLE_FLASH_CHANCE:
		_flicker.append([_rng.randf_range(0.09, 0.2), strength * _rng.randf_range(0.5, 0.9)])
	_thunder_queue.append([lerpf(B.THUNDER_DELAY_MIN, B.THUNDER_DELAY_MAX, dist), dist])


# ------------------------------------------------------------------------------------------------ Ausgabe

## Fertige Werte für `DayNight.set_weather` (die Rechnung steht hier, das Licht bleibt im Kern ohne Wissen über das Wetter).
func sky_values() -> Dictionary:
	var cloud := float(values["cloud"])
	var dark := float(values["dark"])
	var fog := float(values["fog"])
	var rain := float(values["rain"])
	var cover := clampf(cloud * 0.85 + dark * 0.5, 0.0, 1.0)
	return {
		"sun_mul": 1.0 - B.SUN_DIM * clampf(cloud * 0.8 + dark * 0.6, 0.0, 1.0),
		"gray": cover,
		"gray_day": B.SKY_GRAY.darkened(dark * 0.55),
		"gray_night": B.SKY_GRAY_NIGHT,
		"fog_add": fog * B.FOG_DENSITY_ADD + rain * B.FOG_RAIN_ADD,
		"fog_mix": clampf(fog * 0.8 + rain * 0.5 + cloud * 0.2, 0.0, 1.0),
		"fog_color": B.FOG_GRAY,
		"ambient_mul": 1.0 - 0.28 * dark - 0.1 * cloud,
		"flash_ambient": flash * B.FLASH_AMBIENT,
		"flash_sun": flash * B.FLASH_SUN,
		"night_floor": clampf(dark * 0.9 - 0.12, 0.0, 0.6),
		"wet": wet,
	}


## Für das Ereignis `weather_changed` und für andere Systeme.
func describe() -> Dictionary:
	return {
		"state": state, "name": String(B.STATE_NAMES[state]), "rain": float(values["rain"]), "cloud": float(values["cloud"]),
		"fog": float(values["fog"]), "wind": wind_gust, "storm": float(values["storm"]), "wet": wet, "puddle": puddle,
	}
