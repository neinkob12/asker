extends Node
## Autoload "GameState": der ganze Spielerzustand an einer Stelle (Gesundheit, Geld, Ware, Joints, Aufmerksamkeit, Uhr,
## Stammkunden, Hinweise). Speichern und Laden als JSON nach user://. Keine Szenen-Logik, nur Regeln und Zahlen.

signal changed
signal toast(text: String, kind: String)     # kind: "gain", "loss", "info", "warn"
signal died
signal revived(by_joint: bool)
signal gave_up(loss: float, hours: float)
signal arrested(lost_grams: int, lost_money: float)
signal sale_made(price_total: float, grams: int, world_pos: Vector3)
signal new_game_started

const SAVE_VERSION := SaveStore.VERSION


## Meldet einen Verkauf (der Streifen reagiert darauf). Das Signal selbst löst nur diese Funktion aus.
func announce_sale(price_total: float, grams: int, world_pos: Vector3) -> void:
	sale_made.emit(price_total, grams, world_pos)

var save_path := "user://savegame.json"
var autosave_enabled := true
# Auftrag 56 (Spielstände, docs/spielstaende.md)
var run_id := ""                    # Kennung dieses Laufs: „Neues Spiel“ überschreibt den vorigen nicht mehr
var test_run := ""                  # Kennung eines Testspielstands; dann geht alles Automatische in eine eigene Datei
var hold_saves := false             # Hauptmenü: noch kein Spiel, nichts schreiben
var autosave_fn := Callable()       # speichert an einer sicheren Stelle und ohne Ruckler (setzt das System `saves`)
var meta_fn := Callable()           # Kopf des Stands (Ort, Bild, Datum) für die Ladeseite
var load_error := ""                # Satz für den Spieler, wenn beim Laden etwas nicht stimmte
var _own_run := "?"                 # Lauf in der eigenen Datei ("?" = noch nicht nachgesehen)

var health := Balance.HEALTH_MAX
var invulnerable := false          # Testmenü: kein Schaden (steht nicht im Spielstand)
var dirty := Balance.START_DIRTY
var clean := Balance.START_CLEAN
var stock: Dictionary = {}          # Sorte -> Gramm
var joints := Balance.START_JOINTS
var attention := 0.0
var hour := Balance.START_HOUR
var day := 0                        # Tage seit Start
var weekday := Balance.START_WEEKDAY
var position := Vector3.ZERO        # nur zum Speichern
var yaw := 0.0
var has_position := false
var regulars: Dictionary = {}       # Kunden-ID (String) -> Vertrauen
var tips_enabled := true
var tips_seen: Array = []
var sales_count := 0
var sales_total := 0.0
var reputation := 0.0               # Ruf im Veedel, 0 bis 100 (Auftrag 56)
var suppliers: Dictionary = {}      # Lieferant -> Zustand (Regeln in `Suppliers`, Auftrag 56)

var down := false
var down_time := 0.0
var dizzy_left := 0.0
var since_hit := 99.0
var world_seed := Balance.WORLD_SEED
var rng := RandomNumberGenerator.new()
var _autosave_timer := 0.0
## Eigene Abschnitte der Systeme im Spielstand (Auftrag 54): Kennung -> {save, load, reset}. Ein System meldet sich mit
## `register_section` an und muss diese Datei nicht ändern.
var _sections := {}
var _section_data := {}            # geladene Abschnitte (auch von Systemen, die gerade nicht laufen: sie gehen nicht verloren)

const WEEKDAYS := ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]


func _ready() -> void:
	reset()


func reset() -> void:
	health = Balance.HEALTH_MAX
	dirty = Balance.START_DIRTY
	clean = Balance.START_CLEAN
	stock = {Balance.PRODUCT: Balance.START_GRAMS}
	joints = Balance.START_JOINTS
	attention = 0.0
	hour = Balance.START_HOUR
	day = 0
	weekday = Balance.START_WEEKDAY
	position = Vector3.ZERO
	yaw = 0.0
	has_position = false
	regulars = {}
	sales_count = 0
	sales_total = 0.0
	reputation = 0.0
	suppliers = {}
	down = false
	down_time = 0.0
	dizzy_left = 0.0
	since_hit = 99.0
	world_seed = Balance.WORLD_SEED
	rng.seed = world_seed
	run_id = ""
	test_run = ""
	_sections_reset()
	changed.emit()


## Neues Spiel; die Hinweise der ersten Minute bleiben gesehen (sie erscheinen nur beim allerersten Start).
func new_game() -> void:
	var keep_tips := tips_seen.duplicate()
	var keep_enabled := tips_enabled
	reset()
	tips_seen = keep_tips
	tips_enabled = keep_enabled
	new_game_started.emit()


# --- Abschnitte der Systeme ---

## Meldet einen eigenen Abschnitt im Spielstand an. `save_cb() -> Dictionary` liefert reine JSON-Daten (Zahlen, Texte, Listen,
## Dictionaries; Vector3 als [x, y, z]), `load_cb(d: Dictionary)` liest sie wieder (fehlende Felder mit Standardwert!),
## `reset_cb()` setzt bei "Neues Spiel" zurück. Liegt schon ein geladener Stand vor, wird `load_cb` sofort gerufen.
func register_section(id: String, save_cb: Callable, load_cb: Callable, reset_cb := Callable()) -> void:
	_sections[id] = {"save": save_cb, "load": load_cb, "reset": reset_cb, "owner": save_cb.get_object_id()}
	if _section_data.has(id) and typeof(_section_data[id]) == TYPE_DICTIONARY:
		if save_cb.is_valid():
			_section_data[id] = SaveStore.fit(_section_data[id], save_cb.call())
		load_cb.call(_section_data[id])


## Abschnitte, deren System mit der alten Szene verschwunden ist, fliegen hier heraus, ohne dass jemand ihre Callables anfasst:
## Bei einer Lambda mit freigegebenem Besitzer ist auf `is_valid()` kein Verlass (siehe `events.gd`).
func _drop_dead_sections() -> void:
	for id: String in _sections.keys():
		if not is_instance_id_valid(_sections[id]["owner"]):
			_sections.erase(id)


func _sections_to_dict() -> Dictionary:
	_drop_dead_sections()
	var out := _section_data.duplicate(true)
	for id in _sections:
		var cb: Callable = _sections[id]["save"]
		if cb.is_valid():
			out[id] = cb.call()
	return out


func _sections_reset() -> void:
	_section_data = {}
	_drop_dead_sections()
	for id in _sections:
		var cb: Callable = _sections[id]["reset"]
		if cb.is_valid():
			cb.call()


# --- Geld und Ware ---

func total_grams() -> int:
	var n := 0
	for k in stock:
		n += int(stock[k])
	return n


func grams_of(sort: String = Balance.PRODUCT) -> int:
	return int(stock.get(sort, 0))


func add_grams(sort: String, g: int) -> void:
	stock[sort] = grams_of(sort) + g
	changed.emit()


func take_grams(sort: String, g: int) -> bool:
	if grams_of(sort) < g:
		return false
	stock[sort] = grams_of(sort) - g
	changed.emit()
	return true


func add_dirty(amount: float, show_toast := true) -> void:
	dirty += amount
	changed.emit()
	if show_toast and absf(amount) >= 0.5:
		toast.emit(("+%d €" if amount > 0 else "−%d €") % int(roundf(absf(amount))), "gain" if amount > 0 else "loss")


func spend_dirty(amount: float) -> bool:
	if dirty < amount:
		return false
	add_dirty(-amount)
	return true


## Ruf ändern (0 bis 100). Oben wird es zäher: Ab 50 zählt jeder Punkt nur noch halb.
func add_reputation(delta: float) -> void:
	if delta > 0.0 and reputation >= 50.0:
		delta *= 0.5
	reputation = clampf(reputation + delta, 0.0, 100.0)
	changed.emit()


## Spielstunden seit Beginn des ersten Tages (für Fristen und Zeitfenster).
func abs_hour() -> float:
	return float(day) * 24.0 + hour


# --- Aufmerksamkeit ---

func add_attention(amount: float) -> void:
	attention = clampf(attention + amount, 0.0, 100.0)
	changed.emit()


func set_attention(value: float) -> void:
	attention = clampf(value, 0.0, 100.0)
	changed.emit()


# --- Gesundheit, Sterben ---

func hurt(amount: float) -> void:
	if down or amount <= 0.0 or invulnerable:
		return
	health = maxf(health - amount, 0.0)
	since_hit = 0.0
	changed.emit()
	if health <= 0.0:
		down = true
		down_time = 0.0
		died.emit()


func heal(amount: float) -> void:
	health = minf(health + amount, Balance.HEALTH_MAX)
	changed.emit()


func can_use_joint() -> bool:
	return down and joints > 0


## Joint rauchen: steht mit 35 % Gesundheit wieder auf, kurz benommen. Gibt false zurück, wenn es nicht geht.
func revive_with_joint() -> bool:
	if not can_use_joint():
		return false
	joints -= 1
	health = Balance.HEALTH_MAX * Balance.JOINT_HEALTH
	down = false
	down_time = 0.0
	dizzy_left = Balance.DIZZY_TIME
	since_hit = 0.0
	changed.emit()
	revived.emit(true)
	return true


## Aufgeben: 6 Stunden später am Büdchen, volle Gesundheit, 30 % weniger Schwarzgeld (mindestens 100 €, nie mehr als da ist).
func give_up() -> float:
	if not down:
		return 0.0
	var loss := minf(maxf(dirty * Balance.GIVE_UP_MONEY_SHARE, Balance.GIVE_UP_MONEY_MIN), dirty)
	loss = floorf(loss)
	dirty -= loss
	health = Balance.HEALTH_MAX
	down = false
	down_time = 0.0
	dizzy_left = 0.0
	attention = 0.0
	skip_hours(Balance.GIVE_UP_HOURS)
	changed.emit()
	gave_up.emit(loss, Balance.GIVE_UP_HOURS)
	revived.emit(false)
	return loss


## Festnahme: Ware am Körper weg, ein Teil Schwarzgeld weg, Aufmerksamkeit auf null.
func arrest() -> Dictionary:
	var lost_g := total_grams()
	for k in stock:
		stock[k] = 0
	var lost_m := floorf(minf(maxf(dirty * Balance.ARREST_MONEY_SHARE, Balance.ARREST_MONEY_MIN), dirty))
	dirty -= lost_m
	attention = 0.0
	changed.emit()
	arrested.emit(lost_g, lost_m)
	return {"grams": lost_g, "money": lost_m}


# --- Uhr (die eigentliche Uhr läuft in DayNight, hier nur Stand und Sprung) ---

## Uhr um Stunden vorstellen (Zustand; DayNight liest ihn danach mit `load_from_state`).
func skip_hours(hours: float) -> void:
	var h := hour + hours
	while h >= 24.0:
		h -= 24.0
		day += 1
		weekday = posmod(weekday + 1, 7)
	hour = h


func weekday_text() -> String:
	return WEEKDAYS[posmod(weekday, 7)]


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	return "%02d:%02d" % [h, m]


## "day" 7–17 Uhr, "evening" 17–22, "night" sonst.
func phase(h: float = -1.0) -> String:
	if h < 0.0:
		h = hour
	if h >= 7.0 and h < 17.0:
		return "day"
	if h >= 17.0 and h < 22.0:
		return "evening"
	return "night"


func street_price(h: float = -1.0) -> float:
	if h < 0.0:
		h = hour
	var f := 1.0
	for e in Balance.PRICE_BY_HOUR:
		if h >= float(e[0]):
			f = float(e[1])
	return roundf(Balance.STREET_PRICE * f)


# --- Stammkunden ---

func trust_of(customer_id: int) -> int:
	return int(regulars.get(str(customer_id), 0))


func add_trust(customer_id: int, delta: int) -> void:
	regulars[str(customer_id)] = clampi(trust_of(customer_id) + delta, -3, Balance.TRUST_MAX)


# --- Hinweise der ersten Minute ---

func tip_seen(id: String) -> void:
	if not tips_seen.has(id):
		tips_seen.append(id)


# --- Takt ---

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	since_hit += delta
	if down:
		down_time += delta
	elif health < Balance.HEALTH_MAX and since_hit > Balance.HEALTH_REGEN_DELAY:
		health = minf(health + Balance.HEALTH_REGEN_PER_SECOND * delta, Balance.HEALTH_MAX)
		changed.emit()
	if dizzy_left > 0.0:
		dizzy_left = maxf(dizzy_left - delta, 0.0)
	if autosave_enabled:
		_autosave_timer += delta
		if _autosave_timer >= Balance.AUTOSAVE_SECONDS:
			_autosave_timer = 0.0
			if autosave_fn.is_valid():
				autosave_fn.call()
			elif not hold_saves:
				save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and autosave_enabled and not hold_saves:
		save()


# --- Speichern und Laden ---

## Daten so, wie sie nach dem Laden aus JSON aussehen (Zahlen als Kommazahl, Schlüssel sortiert): Zweimal gespeichert ist gleich gespeichert.
func plain(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d, "", true, true))


func to_dict() -> Dictionary:
	var out := to_dict_core()
	out["sections"] = _sections_to_dict()
	return out


## Der Stand ohne die Abschnitte der Systeme.
func to_dict_core() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"health": health, "dirty": dirty, "clean": clean, "stock": stock, "joints": joints,
		"attention": attention, "hour": hour, "day": day, "weekday": weekday,
		"pos": [position.x, position.y, position.z], "yaw": yaw, "has_pos": has_position,
		"regulars": regulars, "tips_enabled": tips_enabled, "tips_seen": tips_seen,
		"sales_count": sales_count, "sales_total": sales_total,
		"reputation": reputation, "suppliers": plain(suppliers),
		"run": run(), "test": test_run,
		"down": down, "world_seed": world_seed, "rng_state": str(rng.state),
	}


## Kennung dieses Laufs (beim ersten Speichern vergeben).
func run() -> String:
	if run_id == "":
		run_id = "%x%04x" % [int(Time.get_unix_time_from_system()), randi() % 65536]
	return run_id


func from_dict(raw: Dictionary) -> void:
	# Auftrag 56: falsche Typen und unendliche Zahlen fallen weg, bevor eine Regel sie sieht
	var d: Dictionary = SaveStore.fit(raw, to_dict_core())
	run_id = String(d.get("run", ""))
	test_run = String(d.get("test", ""))
	health = float(d.get("health", Balance.HEALTH_MAX))
	dirty = float(d.get("dirty", Balance.START_DIRTY))
	clean = float(d.get("clean", Balance.START_CLEAN))
	stock = {}
	var st: Dictionary = d.get("stock", {})
	for k in st:
		# unbekannte Sorten (alter oder fremder Stand) zählen als normales Gras, damit keine Ware verschwindet
		var sort_id := String(k) if Sorts.has(String(k)) else Balance.PRODUCT
		if st[k] is float or st[k] is int:
			stock[sort_id] = int(stock.get(sort_id, 0)) + maxi(int(st[k]), 0)
	joints = int(d.get("joints", Balance.START_JOINTS))
	attention = float(d.get("attention", 0.0))
	hour = float(d.get("hour", Balance.START_HOUR))
	day = int(d.get("day", 0))
	weekday = int(d.get("weekday", Balance.START_WEEKDAY))
	var p: Array = d.get("pos", [0, 0, 0])
	if p.size() < 3 or not p.all(func(x: Variant) -> bool: return x is float or x is int):
		p = [0, 0, 0]
		d["has_pos"] = false
	position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	yaw = float(d.get("yaw", 0.0))
	has_position = bool(d.get("has_pos", false))
	regulars = {}
	var rg: Dictionary = d.get("regulars", {})
	for k in rg:
		if rg[k] is float or rg[k] is int:
			regulars[String(k)] = int(rg[k])
	tips_enabled = bool(d.get("tips_enabled", true))
	tips_seen = (d.get("tips_seen", []) as Array).duplicate()
	sales_count = int(d.get("sales_count", 0))
	sales_total = float(d.get("sales_total", 0.0))
	# Auftrag 56: ältere Stände kennen weder Ruf noch Lieferanten; der Ruf ergibt sich dort aus den Verkäufen
	reputation = clampf(float(d.get("reputation", minf(sales_count * 0.5, 30.0))), 0.0, 100.0)
	suppliers = {}
	var sup: Variant = d.get("suppliers", {})
	if typeof(sup) == TYPE_DICTIONARY:
		for k in sup:
			if Suppliers.DEFS.has(k) and typeof(sup[k]) == TYPE_DICTIONARY:
				suppliers[String(k)] = (sup[k] as Dictionary).duplicate(true)
	down = false           # tot wird nie gespeichert: wer geladen wird, steht
	if health <= 0.0:
		health = Balance.HEALTH_MAX * 0.5
	world_seed = int(d.get("world_seed", Balance.WORLD_SEED))
	rng.seed = world_seed
	rng.state = int(String(d.get("rng_state", "0")))
	var sec: Variant = d.get("sections", {})
	_section_data = (sec as Dictionary).duplicate(true) if typeof(sec) == TYPE_DICTIONARY else {}
	_drop_dead_sections()
	for id in _sections:
		if _section_data.has(id) and typeof(_section_data[id]) == TYPE_DICTIONARY:
			var cb: Callable = _sections[id]["load"]
			var shape: Callable = _sections[id]["save"]
			if cb.is_valid():
				if shape.is_valid():
					_section_data[id] = SaveStore.fit(_section_data[id], shape.call())
				cb.call(_section_data[id])
	changed.emit()


## Hat der Spieler schon einmal gespielt (Speicherstand vorhanden)?
func has_save() -> bool:
	return FileAccess.file_exists(save_path) or FileAccess.file_exists(save_path + ".bak")


## Wohin dieser Lauf automatisch gespeichert wird: Ein Testspielstand hat seine eigene Datei.
func active_path() -> String:
	return save_path if test_run == "" else SaveStore.test_path()


## Der ganze Stand mit Kopf, fertig zum Schreiben (niemand ändert ihn mehr).
func snapshot() -> Dictionary:
	var meta: Dictionary = meta_fn.call() if meta_fn.is_valid() else {"saved_at": int(Time.get_unix_time_from_system())}     # zuerst: hält im Auto den Ort fest
	var d := to_dict().duplicate(true)
	d["meta"] = meta
	return d


## Hebt den eigenen Stand eines anderen Laufs auf, bevor dieser Lauf die Datei übernimmt.
func keep_previous() -> void:
	if test_run != "" or _own_run == run():
		return
	SaveStore.finish()
	if FileAccess.file_exists(save_path):
		var old := SaveStore.read(save_path)
		if not old["ok"]:
			SaveStore.copy(save_path, save_path.get_basename() + "_unlesbar.json")      # nie etwas wegwerfen, das jemand noch retten will
		elif String(old["data"].get("run", "")) != run_id:
			SaveStore.copy(save_path, SaveStore.previous_path(save_path))
	_own_run = run_id


func save() -> bool:
	keep_previous()
	var err := SaveStore.write(active_path(), snapshot())
	if err != "":
		push_warning("Speichern nicht möglich: %s" % err)
	return err == ""


## Lädt den automatischen Stand. Geht das nicht, bleibt alles, wie es ist, und `load_error` sagt, warum.
func load_game(path := "") -> bool:
	var r := SaveStore.read(path if path != "" else save_path)
	load_error = String(r["error"])
	if not r["ok"]:
		return false
	from_dict(r["data"])
	if path == "" or path == save_path:
		_own_run = run()                      # ein alter Stand ohne Kennung bekommt jetzt eine
	return true


func delete_save() -> void:
	SaveStore.delete(save_path)
	SaveStore.delete(SaveStore.previous_path(save_path))
	_own_run = "?"
