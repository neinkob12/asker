extends Node
## Rumpf von `check_look.gd`:
##   Farben   Lesbarkeit (Kontrast nach WCAG) und Abstand der Akzentfarbe zu den Bedeutungsfarben, auch bei drei Arten von Farbfehlsichtigkeit
##   Formen   Fläche je Fach mindestens wie bisher, Symbol und Zahl liegen frei im Fach, das Rad passt ins kleinste Fenster
##   Wechsel  live umgeschaltet sieht jede Anzeige genauso aus wie neu gebaut, und zurück ist zurück

## Bedeutung -> kleinster Abstand der Akzentfarbe (OKLab × 100: normal, schlechteste Farbfehlsichtigkeit). Ab etwa 2 sieht man einen
## Unterschied nebeneinander, ab 10 hält man zwei Farben auch getrennt nicht für dieselbe.
const MIN_NORMAL := 12.0
const MIN_CVD := 7.0
const MEANING := ["CLEAN", "DIRTY", "MISSION", "LAW", "DANGER", "HEALTH"]
## Simulation nach Machado 2009 (volle Ausprägung), Zeilen der Matrix für lineares Licht
const CVD := {
	"normal": [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
	"rotblind": [0.152286, 1.052583, -0.204868, 0.114503, 0.786281, 0.099216, -0.003882, -0.048116, 1.051998],
	"grünblind": [0.367322, 0.860646, -0.227968, 0.280085, 0.672501, 0.047413, -0.01182, 0.04294, 0.968881],
	"blaublind": [1.255528, -0.076749, -0.178779, -0.078411, 0.930809, 0.147602, 0.004733, 0.691367, 0.3039],
}

var checks := 0
var bad := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		bad += 1
	print("  OK     " if cond else "  FEHLER ", what)


func run() -> int:
	print("Farben")
	_colors()
	print("Formen")
	_forms()
	print("Wechsel im laufenden Spiel")
	await _switching()
	print("%d Prüfungen, %d Fehler" % [checks, bad])
	return bad


# --- Farben ---

static func _lab(c: Color, m: Array) -> Vector3:
	var l := c.srgb_to_linear()
	var r := clampf(m[0] * l.r + m[1] * l.g + m[2] * l.b, 0.0, 1.0)
	var g := clampf(m[3] * l.r + m[4] * l.g + m[5] * l.b, 0.0, 1.0)
	var b := clampf(m[6] * l.r + m[7] * l.g + m[8] * l.b, 0.0, 1.0)
	var x := pow(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b, 1.0 / 3.0)
	var y := pow(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b, 1.0 / 3.0)
	var z := pow(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b, 1.0 / 3.0)
	return Vector3(0.2104542553 * x + 0.793617785 * y - 0.0040720468 * z, 1.9779984951 * x - 2.428592205 * y + 0.4505937099 * z,
			0.0259040371 * x + 0.7827717662 * y - 0.808675766 * z)


static func _dist(a: Color, b: Color, kind: String) -> float:
	return 100.0 * _lab(a, CVD[kind]).distance_to(_lab(b, CVD[kind]))


func _nearest(c: Color, p: Dictionary) -> Dictionary:
	var out := {"normal": INF, "cvd": INF, "a": "", "b": ""}
	for m: String in MEANING:
		var d := _dist(c, p[m], "normal")
		if d < out["normal"]:
			out["normal"] = d
			out["a"] = m
		for k: String in CVD:
			d = _dist(c, p[m], k)
			if k != "normal" and d < out["cvd"]:
				out["cvd"] = d
				out["b"] = "%s, %s" % [m, k]
	return out


func _colors() -> void:
	ok(UiPalettes.DEFAULT == "bisher" and UiStyle.palette == "bisher" and WheelForm.DEFAULT == "turm", "Standard ist das bisherige Aussehen")
	ok(UiPalettes.find("b") == "rhein" and UiPalettes.find("Ziegel") == "ziegel" and UiPalettes.find("0") == "bisher" and WheelForm.find("2") == "kranz",
			"Auswahl nach Buchstabe, Name und Nummer")
	var roles := UiPalettes.full(UiPalettes.DEFAULT).keys()
	roles.sort()
	for id: String in UiPalettes.ORDER:
		var p := UiPalettes.full(id)
		var name := "%s %s" % [UiPalettes.DATA[id]["tag"], UiPalettes.DATA[id]["name"]]
		var near := _nearest(p["ACCENT"], p)
		var line := "%s: Akzent am nächsten an %s %.0f, farbfehlsichtig %.0f (%s)" % [name, near["a"], near["normal"], near["cvd"], near["b"]]
		if id == UiPalettes.DEFAULT:
			print("         zum Vergleich ", line)
			continue
		var keys := p.keys()
		keys.sort()
		ok(keys == roles and (p["MAP"] as Dictionary).size() == 11 and (p["APPS"] as Dictionary).size() == 5, "%s: alle Rollen belegt" % name)
		var flat := UiPalettes.flat(id)
		var seen := {}
		for k: String in flat:
			seen[(flat[k] as Color).to_html(false)] = true
		ok(seen.size() == flat.size(), "%s: jede der %d Rollen hat eine eigene Zahl (sonst färbt das Umschalten falsch um)" % [name, flat.size()])
		ok(near["normal"] >= MIN_NORMAL and near["cvd"] >= MIN_CVD, line)
		var low := INF
		var which := ""
		for m: String in MEANING + ["SECOND", "INFO", "WHITE", "GOODS", "JOINT", "ARMOR", "NOTE", "LOSS", "FIRE", "ROUTE"]:
			var k := UiStyle.contrast(p[m], p["INK"])
			if k < low:
				low = k
				which = m
		ok(low >= 5.0, "%s: Schriftfarben auf dem Dunkelton, kleinster Kontrast %.1f (%s)" % [name, low, which])
		UiStyle.apply_palette(id)
		var on_a := UiStyle.contrast(p["ACCENT"], UiStyle.on(p["ACCENT"]))
		var on_f := UiStyle.contrast(p["FILL"], UiStyle.on(p["FILL"]))
		ok(on_a >= 4.5 and on_f >= 4.5, "%s: Schrift auf dem gewählten Fach %.1f, auf dem Hauptknopf %.1f" % [name, on_a, on_f])
		# bei Tag liegt der Dunkelton durchscheinend über hellem Himmel, die Fächer daneben müssen trotzdem dunkler bleiben als das gewählte
		var sky := Color(0.86, 0.9, 0.94)
		var seg := sky.lerp(p["INK"], 0.5).lerp(p["INK"], 0.78)
		ok(UiStyle.contrast(seg, UiStyle.WHITE) >= 7.0, "%s: weiße Symbole vor hellem Himmel, Kontrast %.1f" % [name, UiStyle.contrast(seg, UiStyle.WHITE)])
		ok(_dist(p["ACCENT"], seg, "normal") >= 18.0, "%s: gewähltes Fach hebt sich von den anderen ab (%.0f)" % [name, _dist(p["ACCENT"], seg, "normal")])
		var hue := (p["ACCENT"] as Color).h * 360.0
		ok((p["ACCENT"] as Color).s < 0.2 or hue < 250.0, "%s: kein Pink oder Lila (Farbton %.0f°)" % [name, hue])
		var money := INF
		for k: String in CVD:
			money = minf(money, _dist(p["CLEAN"], p["DIRTY"], k))
		ok(_dist(p["CLEAN"], p["DIRTY"], "normal") >= 12.0 and _dist(p["DANGER"], p["LAW"], "normal") >= 30.0,
				"%s: sauberes und schwarzes Geld %.0f auseinander (farbfehlsichtig %.0f), Gefahr und Polizei %.0f" % [name, _dist(p["CLEAN"], p["DIRTY"], "normal"), money, _dist(p["DANGER"], p["LAW"], "normal")])
	UiStyle.apply_palette(UiPalettes.DEFAULT)


# --- Formen ---

static func _area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		a += pts[i].cross(pts[(i + 1) % pts.size()])
	return absf(a) * 0.5


func _forms() -> void:
	var ref := WheelForm.get_form("turm")
	for which: String in WheelForm.ALL:
		var f := WheelForm.get_form(which)
		var name := String(WheelForm.ALL[which][1])
		for n: int in [3, 4, 5, 7]:                      # zu Fuß sieben Fächer, im Auto weniger
			var least := INF
			var most_out := 0.0
			var hits := 0
			var free := 0
			var polys := []
			for i in n:
				var seg := f.segment(i, n)
				var pts: PackedVector2Array = seg["points"]
				polys.append(pts)
				least = minf(least, _area(pts))
				for p in pts:
					most_out = maxf(most_out, p.length())
				var at := Vector2.from_angle(seg["mid"]) * f.item_r
				if Geometry2D.is_point_in_polygon(at, pts):
					hits += 1
				# Feld für Symbol und Zahl: breit wie eine Langwaffe, hoch bis unter die Munition
				var box := PackedVector2Array([at + Vector2(-40, -30), at + Vector2(40, -30), at + Vector2(24, 38), at + Vector2(-24, 38)])
				var clear := true
				for corner in box:
					clear = clear and Geometry2D.is_point_in_polygon(corner, pts)
				free += int(clear)
			var today := _area(ref.segment(0, n)["points"])
			ok(least >= today * 0.98, "%s, %d Fächer: kleinstes Fach %.0f px² (Torturm %.0f)" % [name, n, least, today])
			ok(hits == n and free == n, "%s, %d Fächer: Symbol und Zahl liegen im Fach (%d von %d)" % [name, n, free, n])
			ok(most_out <= f.tip + 0.5 and f.item_r > f.inner + 30.0, "%s, %d Fächer: weitester Punkt %.0f, angegeben %.0f" % [name, n, most_out, f.tip])
			var cut := 0
			for i in n:
				cut += Geometry2D.intersect_polygons(polys[i], polys[(i + 1) % n]).size()
			ok(cut == 0, "%s, %d Fächer: kein Fach liegt auf dem nächsten" % [name, n])
		var r := (f.tip + WheelView.PUSH + 3.0) * 0.7                # Maßstab im kleinsten Fenster
		ok(r * 2.0 <= 540.0, "%s: passt in 960 × 540 (%.0f Bildpunkte hoch)" % [name, r * 2.0])


# --- Wechsel ---

## Alles, was man an Farben sieht, in fester Reihenfolge.
static func _seen(n: Node, out: Array, path := "") -> void:
	if n is Control:
		for k: String in UiLook.FONT_COLORS:
			if n.has_theme_color_override(k):
				out.append("%s %s %s" % [path, k, n.get_theme_color(k).to_html()])
		for k: String in UiLook.BOXES:
			if n.has_theme_stylebox_override(k) and n.get_theme_stylebox(k) is StyleBoxFlat:
				var b := n.get_theme_stylebox(k) as StyleBoxFlat
				out.append("%s %s %s %s" % [path, k, b.bg_color.to_html(), b.border_color.to_html()])
	if n is CanvasItem:
		for k: String in UiLook.OWN:
			if n.get(k) is Color:
				out.append("%s .%s %s" % [path, k, (n.get(k) as Color).to_html()])
	if n is RichTextLabel and (n as RichTextLabel).text.contains("[color="):
		out.append("%s text %s" % [path, (n as RichTextLabel).text])
	if n is MapView:
		out.append("%s .route_color %s" % [path, (n as MapView).route_color.to_html()])
	for c in n.get_children(true):
		_seen(c, out, "%s/%s" % [path, c.get_class()])


## Das Pausenmenü mit allen Schaltern des Spiels passt ins kleinste Fenster (960 × 540 im Maßstab 0,7).
func _pause_fits() -> void:
	var fx: Node = (load("res://tools/hud_fixture.gd") as GDScript).new()
	add_child(fx)
	fx.build()
	while fx.menus.pause_toggles.size() < 9:                  # im Spiel sind es neun zu den vier festen
		fx.menus.add_pause_toggle("Schalter", func() -> bool: return true, func(_v: bool) -> void: pass)
	fx.menus.build_stamp = "0000000"
	fx.menus.open_pause()
	await fx.frames(3)
	var tall := 0.0                                           # headless ist das Fenster winzig, deshalb zählt die Höhe des Inhalts; je 16 Rand oben und unten (vor den zwei neuen Schaltern waren es 10)
	for v: VBoxContainer in fx.menus.root.find_children("*", "VBoxContainer", true, false):
		tall = maxf(tall, v.get_combined_minimum_size().y)
	ok(tall > 500.0 and tall <= 540.0 / 0.7 - 32.0, "Pausenmenü mit %d Schaltern ist %.0f hoch, Platz ist %.0f" % [fx.menus.pause_toggles.size() + 4, tall, 540.0 / 0.7])
	fx.menus.close()
	fx.queue_free()
	await get_tree().process_frame


func _picture(state: String, start: String, end: String) -> Array:
	UiStyle.apply_palette(start)
	var fx: Node = (load("res://tools/hud_fixture.gd") as GDScript).new()
	add_child(fx)
	fx.build()
	await fx.apply(state)
	if end != start:
		UiLook.switch_palette(get_tree(), end)
	await fx.frames(2)
	var out := []
	_seen(fx, out)
	fx.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	return out


func _switching() -> void:
	await _pause_fits()
	for pair: Array in [["alles", "rhein"], ["pause", "laterne"], ["handy", "ziegel"], ["auftrag", "emaille"], ["tasten", "kupfer"], ["fahndung3", "rhein"], ["karte", "laterne"], ["untertitel", "kupfer"]]:
		for dir: Array in [[UiPalettes.DEFAULT, pair[1]], [pair[1], UiPalettes.DEFAULT]]:
			var live: Array = await _picture(pair[0], dir[0], dir[1])
			var fresh: Array = await _picture(pair[0], dir[1], dir[1])
			var wrong := []
			for i in mini(live.size(), fresh.size()):
				if live[i] != fresh[i]:
					wrong.append("%s statt %s" % [live[i], String(fresh[i]).get_slice(" ", 2) if not String(fresh[i]).contains(" text ") else fresh[i]])
			ok(live.size() == fresh.size() and live.size() > 20 and wrong.is_empty(), "%s, %s auf %s: %d Farben wie neu gebaut" % [pair[0], dir[0], dir[1], live.size()])
			for w: String in wrong.slice(0, 6):
				print("         ", w)
	UiStyle.apply_palette(UiPalettes.DEFAULT)
