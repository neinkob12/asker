extends Node
## Testmenü (Auftrag 54): Eine Seite im Pausenmenü, auf der man sich zum Ausprobieren alles holt, was es im Spiel gibt:
## Geld, Ware, Joints, Waffen und Munition, volle Gesundheit, Ruhe vor der Polizei, eine Uhrzeit, einen Ort.
## Beschreibung: docs/testmenue.md. Das System kennt nur den Kern (`GameState`, `game.patrol`, `game.day_night`, `game.customers`).
##
## **Andere Systeme hängen ihre Dinge selbst ein.** Beim Öffnen der Seite fragt das Testmenü mit dem Ereignis `cheats_collect`:
##   Events.on("cheats_collect", func(d: Dictionary) -> void:
##       d["add"].call("Waffen", "Pistole", func() -> String: armory.give("pistol"); return "Pistole geholt", true)
##       d["place"].call("Zum Waffenhändler", dealer_node))
## `add(gruppe, text, aktion, bei_alles := false)`: ein Knopf; die Aktion darf einen Satz zurückgeben, der dann oben steht.
## `bei_alles` nimmt den Knopf in „Alles holen“ auf. `place(text, Vector3 oder Node3D)`: ein Ort zum Hinversetzen.
## Die Taste F2 öffnet die Seite direkt aus dem Spiel (und schließt sie wieder).
## Startangabe `--cheats` öffnet das Pausenmenü gleich mit dieser Seite; `--systems=…` ohne `cheats` lässt das Menü weg.

const PAGE := "Testmenü"
const ACTION := "cheats_menu"       # Taste F2
const MONEY_STEP := 1000.0          # Euro je Klick
const GRAMS_STEP := 50              # Gramm je Klick
const JOINTS_STEP := 5
const HOURS := [[8.0, "Morgen"], [13.0, "Mittag"], [20.0, "Abend"], [1.0, "Nacht"]]
const PAGE_CHROME := 330.0          # Höhe von Überschrift, Stand, „Alles holen“, „Zurück“ und Rand um die Knopfliste
const MAP_LIMIT := WorldArea.FAR            # weiter draußen ist der Spieler in einem Innenraum (die Räume liegen weit abseits der Karte)
## Reihenfolge der Gruppen auf der Seite; unbekannte Gruppen anderer Systeme kommen dahinter.
const GROUP_ORDER := ["Geld", "Ware", "Waffen", "Körper", "Polizei", "Uhrzeit", "Orte"]

var game: Node
var entries: Array = []             # je Knopf: {group, label, run: Callable, all: bool}
var status_label: Label
var state_label: Label
var used := 0                       # wie oft etwas geholt wurde (für Prüfskripte)


func setup(g: Node) -> void:
	game = g
	name = "System_cheats"
	process_mode = Node.PROCESS_MODE_ALWAYS          # das Pausenmenü hält den Baum an
	if game.menus != null:
		game.menus.add_pause_page(PAGE, _build_page, 640)
	Controls.add_key(ACTION, KEY_F2, "F2   Testmenü")
	if game.args.has("cheats"):
		Events.on("game_ready", _open_at_start)


func _exit_tree() -> void:
	Events.off("game_ready", _open_at_start)


func _open_at_start(_d: Dictionary) -> void:
	open_page()


## Öffnet das Pausenmenü gleich mit der Seite „Testmenü“. Gibt false zurück, wenn gerade ein anderes Fenster offen ist.
func open_page() -> bool:
	var m: Node = game.menus
	if m == null or (m.kind != "" and m.kind != "pause" and m.kind != "page"):
		return false
	if m.kind == "":
		m.open_pause()
	for pg in m.pause_pages:
		if String(pg["label"]) == PAGE:
			m._open_pause_page(pg)
			return true
	return false


## F2: Seite auf, und ist sie schon offen, wieder zu.
func _input(event: InputEvent) -> void:
	if game == null or not game.game_ready or not event.is_action_pressed(ACTION):
		return
	if page_open():
		game.menus.close()
	else:
		open_page()
	get_viewport().set_input_as_handled()


## Ist die Seite gerade zu sehen?
func page_open() -> bool:
	return is_instance_valid(status_label) and status_label.is_inside_tree() and not status_label.is_queued_for_deletion()


# ------------------------------------------------------------------------------------------------ Einträge

## Stellt alle Knöpfe zusammen: erst die des Kerns, dann die der anderen Systeme (Ereignis `cheats_collect`).
func collect() -> void:
	entries.clear()
	add_entry("Geld", "+%s Schwarzgeld" % Glass.euro(MONEY_STEP), func() -> String:
		GameState.add_dirty(MONEY_STEP, false)
		return "%s Schwarzgeld dazu" % Glass.euro(MONEY_STEP), true)
	add_entry("Geld", "+%s sauber" % Glass.euro(MONEY_STEP), func() -> String:
		GameState.clean += MONEY_STEP
		GameState.changed.emit()
		return "%s sauberes Geld dazu" % Glass.euro(MONEY_STEP), true)
	add_entry("Ware", "+%d g %s" % [GRAMS_STEP, Balance.PRODUCT], func() -> String:
		GameState.add_grams(Balance.PRODUCT, GRAMS_STEP)
		return "%d g %s dazu" % [GRAMS_STEP, Balance.PRODUCT], true)
	add_entry("Ware", "+%d Joints" % JOINTS_STEP, func() -> String:
		GameState.joints += JOINTS_STEP
		GameState.changed.emit()
		return "%d Joints dazu" % JOINTS_STEP, true)
	add_entry("Körper", "Voll heilen", func() -> String:
		GameState.heal(Balance.HEALTH_MAX)
		return "Gesundheit voll", true)
	add_entry("Körper", _invulnerable_text(), func() -> String:
		GameState.invulnerable = not GameState.invulnerable
		return "Unverwundbar: %s" % ("an" if GameState.invulnerable else "aus"))
	add_entry("Polizei", "Polizei beruhigen", calm_police)
	for h in HOURS:
		var hour: float = h[0]
		add_entry("Uhrzeit", "%s (%d Uhr)" % [h[1], int(hour)], func() -> String: return set_hour(hour))
	if game.get("respawn_point") != null:
		add_place("Zum Büdchen", game.respawn_point)
	if game.customers != null:
		for sp in game.customers.spots:
			add_place("Treffpunkt %s" % String(sp["name"]), (sp["pos"] as Vector3) + Vector3(0, 0, 2.4))
	Events.send("cheats_collect", {"add": add_entry, "place": add_place})


## Ein Knopf im Testmenü. Die Aktion darf einen Satz zurückgeben (er steht dann oben als Rückmeldung).
func add_entry(group: String, label: String, action: Callable, in_all := false) -> void:
	entries.append({"group": group, "label": label, "run": action, "all": in_all})


## Ein Ort zum Hinversetzen: ein Punkt in der Welt oder ein Node3D (dann sein Platz im Augenblick des Klicks).
func add_place(label: String, where: Variant) -> void:
	add_entry("Orte", label, func() -> String: return teleport(label, where))


func _invulnerable_text() -> String:
	return "Unverwundbar: %s" % ("an" if GameState.invulnerable else "aus")


# ------------------------------------------------------------------------------------------------ Aktionen des Kerns

## Aufmerksamkeit auf null, Verfolgung und Alarm zu Ende.
func calm_police() -> String:
	GameState.set_attention(0.0)
	var p: Node = game.patrol
	if p != null:
		p.hostile_left = 0.0
		p.alarm_left = 0.0
		p.end_chase()
	return "Die Polizei hat dich vergessen"


func set_hour(hour: float) -> String:
	var dn: Node = game.day_night
	if dn == null:
		return "Keine Uhr da"
	dn.hold = false
	dn.hour = hour
	dn.target_hour = hour
	GameState.hour = hour
	dn.apply()
	return "Es ist %d Uhr" % int(hour)


## Versetzt den Spieler. Geht nur zu Fuß und draußen (im Laden oder im Auto würde der Zustand der anderen Systeme reißen).
func teleport(label: String, where: Variant) -> String:
	if game.player_mode() != "" or game.busy_scene or GameState.down:
		return "Versetzen geht nur zu Fuß"
	var from: Vector3 = game.player.global_position
	if maxf(absf(from.x), absf(from.z)) > MAP_LIMIT:
		return "Geh erst aus dem Laden, dann klappt das Versetzen"
	var target := Vector3.ZERO
	if where is Node3D:
		if not is_instance_valid(where):
			return "Den Ort gibt es gerade nicht"
		# zwei Meter daneben; unten dreht sich der Spieler zur Figur
		target = (where as Node3D).global_position + Vector3(0.0, 0.0, 2.0)
	elif where is Vector3:
		target = where
	else:
		return "Den Ort gibt es gerade nicht"
	var nav: RID = game.get_world_3d().navigation_map
	var on_nav := NavigationServer3D.map_get_closest_point(nav, target)
	if on_nav.distance_to(target) < 12.0:
		target = on_nav
	game.player.global_position = target + Vector3(0, 0.3, 0)
	game.player.velocity = Vector3.ZERO
	if where is Node3D:
		var to := (where as Node3D).global_position - target
		if Vector2(to.x, to.z).length() > 0.3:
			game.player.rotation.y = atan2(-to.x, -to.z)
	Events.send("cheat_teleported", {"label": label, "pos": target})
	game.menus.close.call_deferred()
	return label


# ------------------------------------------------------------------------------------------------ Seite

func _build_page() -> Control:
	collect()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(Glass.label("Nur zum Ausprobieren: Hier holst du dir alles, ohne es dir zu verdienen.", 14, Glass.DIM))
	state_label = Glass.label("", 15, Glass.TEXT)
	state_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(state_label)
	status_label = Glass.label("", 15, Glass.GOODS)
	box.add_child(status_label)
	box.add_child(game.menus.button("Alles holen", take_all, 17))
	var scroll := ScrollContainer.new()
	# So hoch, wie das Fenster es zulässt: Bei kleinen Fenstern ragten Überschrift und „Zurück“ sonst aus dem Bild.
	var view_h := float(game.get_viewport().get_visible_rect().size.y)
	scroll.custom_minimum_size = Vector2(620, clampf(view_h - PAGE_CHROME, 150.0, 470.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	box.add_child(scroll)
	for group in _groups():
		list.add_child(Glass.label(group, 15, Glass.ACCENT))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		for e in entries:
			if String(e["group"]) == group:
				flow.add_child(_button(e))
		list.add_child(flow)
	_refresh()
	return box


## Die Gruppen in fester Reihenfolge, unbekannte dahinter in der Reihenfolge, in der sie kamen.
func _groups() -> Array:
	var out: Array = []
	for g in GROUP_ORDER:
		for e in entries:
			if String(e["group"]) == g and not out.has(g):
				out.append(g)
	for e in entries:
		if not out.has(String(e["group"])):
			out.append(String(e["group"]))
	return out


func _button(entry: Dictionary) -> Button:
	var b: Button = game.menus.button(String(entry["label"]), func() -> void: pass, 15)
	b.pressed.connect(func() -> void:
		run_entry(entry)
		if String(entry["label"]).begins_with("Unverwundbar"):
			b.text = _invulnerable_text())
	return b


## Führt einen Eintrag aus und zeigt, was passiert ist.
func run_entry(entry: Dictionary) -> String:
	var cb: Callable = entry["run"]
	if not cb.is_valid():
		return ""
	var said: Variant = cb.call()
	used += 1
	var text := String(said) if said is String and String(said) != "" else String(entry["label"])
	if is_instance_valid(status_label):
		status_label.text = text
	_refresh()
	return text


## Alles, was mit `bei_alles` eingehängt ist: Geld, Ware, Joints, Gesundheit, Waffen, Munition.
func take_all() -> void:
	var n := 0
	for e in entries.duplicate():
		if bool(e["all"]):
			run_entry(e)
			n += 1
	if is_instance_valid(status_label):
		status_label.text = "Alles geholt (%d Dinge)" % n
	_refresh()


## Ein Knopf nach seinem Text (für Prüfskripte und andere Werkzeuge); leer, wenn es ihn nicht gibt.
func find_entry(label: String) -> Dictionary:
	for e in entries:
		if String(e["label"]) == label:
			return e
	return {}


func _refresh() -> void:
	if not is_instance_valid(state_label):
		return
	state_label.text = "Schwarzgeld %s  ·  Sauber %s  ·  Ware %d g  ·  Joints %d  ·  Gesundheit %d" % [
		Glass.euro(GameState.dirty), Glass.euro(GameState.clean), GameState.total_grams(), GameState.joints, int(roundf(GameState.health))]
