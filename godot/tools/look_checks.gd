extends Node
## Rumpf von `check_look.gd`:
##   Farben   Lesbarkeit (Kontrast nach WCAG) und Abstand von Petrol und Messing zu den Bedeutungsfarben, auch bei drei Arten von
##            Farbfehlsichtigkeit; dazu die Suche nach Pink und Lila in allen Anzeigen
##   Rad      Fläche je Fach, Symbol und Zahl liegen frei im Fach, das Rad passt ins kleinste Fenster

## Bedeutung -> kleinster Abstand einer Schmuckfarbe (OKLab × 100: normal, schlechteste Farbfehlsichtigkeit). Ab etwa 2 sieht man einen
## Unterschied nebeneinander, ab 10 hält man zwei Farben auch getrennt nicht für dieselbe.
const MIN_NORMAL := 12.0
const MIN_CVD := 7.0
const MEANING := {"sauberes Geld": UiStyle.CLEAN, "Schwarzgeld": UiStyle.DIRTY, "Auftrag": UiStyle.MISSION, "Polizei": UiStyle.LAW, "Gefahr": UiStyle.DANGER,
	"Gesundheit": UiStyle.HEALTH}
## Farben in Personenbildern und Waren sind keine Farben der Oberfläche.
const PICTURES := ["portrait_paint.gd", "person_look.gd", "sorts.gd", "day_night.gd", "interiors"]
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
	print("Rad")
	_wheel()
	print("Anzeigen")
	await _screens()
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


## Abstände einer Schmuckfarbe zu den Bedeutungsfarben. Farbfehlsichtig liegt die Grenze niedriger: Geld, Gefahr und Polizei stehen immer mit
## eigenem Symbol da, die Farbe ist dort nie das einzige Zeichen.
func _apart(name: String, c: Color, min_normal: float, min_cvd: float) -> void:
	var out := {"normal": INF, "cvd": INF, "a": "", "b": ""}
	for m: String in MEANING:
		for k: String in CVD:
			var d := _dist(c, MEANING[m], k)
			var slot := "normal" if k == "normal" else "cvd"
			if d < out[slot]:
				out[slot] = d
				out["a" if k == "normal" else "b"] = m if k == "normal" else "%s, %s" % [m, k]
	ok(out["normal"] >= min_normal and out["cvd"] >= min_cvd, "%s: am nächsten an %s %.0f, farbfehlsichtig %.0f (%s)" % [name, out["a"], out["normal"], out["cvd"], out["b"]])


func _colors() -> void:
	_apart("Petrol (gewählt)", UiStyle.ACCENT, MIN_NORMAL, MIN_CVD)
	_apart("Weg und Wegpunkt", UiStyle.ROUTE, MIN_NORMAL, 6.0)
	_apart("Messing", UiStyle.SECOND, MIN_NORMAL, 6.0)
	var low := INF
	var which := ""
	var texts := {"Messing": UiStyle.SECOND, "Info": UiStyle.INFO, "Weiß": UiStyle.WHITE, "Ware": UiStyle.GOODS, "Joint": UiStyle.JOINT, "Weste": UiStyle.ARMOR,
			"Hinweis": UiStyle.NOTE, "Verlust": UiStyle.LOSS, "Brand": UiStyle.FIRE, "Weg": UiStyle.ROUTE}
	texts.merge(MEANING)
	for m: String in texts:
		var k := UiStyle.contrast(texts[m], UiStyle.INK)
		if k < low:
			low = k
			which = m
	ok(low >= 5.0, "Schriftfarben auf dem Dunkelton, kleinster Kontrast %.1f (%s)" % [low, which])
	var on_a := UiStyle.contrast(UiStyle.ACCENT, UiStyle.on(UiStyle.ACCENT))
	var on_f := UiStyle.contrast(UiStyle.FILL, UiStyle.on(UiStyle.FILL))
	ok(on_a >= 4.5 and on_f >= 4.5, "Schrift auf dem gewählten Fach %.1f, auf dem Hauptknopf %.1f" % [on_a, on_f])
	# bei Tag liegt der Dunkelton durchscheinend über hellem Himmel, die Fächer müssen trotzdem dunkler bleiben als das gewählte
	var seg := Color(0.86, 0.9, 0.94).lerp(UiStyle.INK, 0.5).lerp(UiStyle.INK, 0.78)
	ok(UiStyle.contrast(seg, UiStyle.WHITE) >= 7.0, "weiße Symbole vor hellem Himmel, Kontrast %.1f" % UiStyle.contrast(seg, UiStyle.WHITE))
	ok(_dist(UiStyle.ACCENT, seg, "normal") >= 18.0, "gewähltes Fach hebt sich von den anderen ab (%.0f)" % _dist(UiStyle.ACCENT, seg, "normal"))
	for ground: String in ["land", "houses", "water", "major", "minor"]:
		ok(_dist(UiStyle.ROUTE, UiStyle.MAP[ground], "normal") >= 15.0, "Weg auf der Karte über „%s“: Abstand %.0f" % [ground, _dist(UiStyle.ROUTE, UiStyle.MAP[ground], "normal")])
	ok(_dist(UiStyle.CLEAN, UiStyle.DIRTY, "normal") >= 12.0 and _dist(UiStyle.DANGER, UiStyle.LAW, "normal") >= 30.0, "sauberes und schwarzes Geld, Gefahr und Polizei bleiben auseinander")
	_no_pink_in_code()


static func _is_pink(c: Color) -> bool:
	return c.h * 360.0 > 250.0 and c.h * 360.0 < 345.0 and maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) > 0.04


## Sucht in jedem Skript, das Anzeigen zeichnet, nach festen Farben in Pink oder Lila.
func _no_pink_in_code() -> void:
	var find := RegEx.create_from_string("Color\\(\\s*\"#?([0-9a-fA-F]{6})|Color\\(([\\d.]+),\\s*([\\d.]+),\\s*([\\d.]+)|color=#([0-9a-fA-F]{6})")
	var files := _scripts("res://scripts")
	var seen := 0
	var hits := []
	for path: String in files:
		var text := FileAccess.get_file_as_string(path)
		if not (text.contains("UiStyle") or text.contains("Glass.")) or PICTURES.any(func(p: String) -> bool: return path.contains(p)):
			continue
		seen += 1
		for m in find.search_all(text):
			var hex := m.get_string(1) + m.get_string(5)
			var c := Color(hex) if hex != "" else Color(float(m.get_string(2)), float(m.get_string(3)), float(m.get_string(4)))
			if _is_pink(c):
				hits.append("%s: %s" % [path.get_file(), m.get_string()])
	ok(seen > 30 and hits.is_empty(), "kein Pink oder Lila in %d Skripten mit Anzeigen %s" % [seen, hits])
	ok(_is_pink(Color(1.0, 0.27, 0.53)) and _is_pink(Color("6a3fc4")) and not _is_pink(UiStyle.ACCENT), "die Suche erkennt das alte Pink und Lila")


static func _scripts(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + d))
	return out


# --- Rad ---

func _area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		a += pts[i].cross(pts[(i + 1) % pts.size()])
	return absf(a) * 0.5


func _wheel() -> void:
	for n: int in [3, 4, 5, 7]:                      # zu Fuß sieben Fächer, im Auto weniger
		var least := INF
		var most_out := 0.0
		var free := 0
		var cut := 0
		var all := WheelView.blocks(n)
		for i in n:
			var pts: PackedVector2Array = all[i]["points"]
			least = minf(least, _area(pts))
			for p in pts:
				most_out = maxf(most_out, p.length())
			var at := Vector2.from_angle(all[i]["mid"]) * (WheelView.INNER + WheelView.OUTER) * 0.5
			# Feld für Symbol und Zahl: breit wie eine Langwaffe, hoch bis unter die Munition
			var clear := true
			for corner: Vector2 in [Vector2(-40, -30), Vector2(40, -30), Vector2(24, 38), Vector2(-24, 38)]:
				clear = clear and Geometry2D.is_point_in_polygon(at + corner, pts)
			free += int(clear)
			cut += Geometry2D.intersect_polygons(pts, all[(i + 1) % n]["points"]).size()
		var ring := (WheelView.OUTER ** 2 - WheelView.INNER ** 2) * PI / n
		ok(least >= ring * 0.95 and free == n and cut == 0, "%d Fächer: kleinstes %.0f px², Symbol und Zahl frei in %d, Überschneidungen %d" % [n, least, free, cut])
		ok(most_out <= WheelView.OUTER + WheelView.TOOTH + 0.5, "%d Fächer: weitester Punkt %.0f" % [n, most_out])
	var r := (WheelView.OUTER + WheelView.TOOTH + WheelView.PUSH + 3.0) * 0.7                # Maßstab im kleinsten Fenster
	ok(r * 2.0 <= 540.0, "passt in 960 × 540 (%.0f Bildpunkte hoch)" % (r * 2.0))


# --- Anzeigen ---

## Baut die Anzeigen wirklich auf und sieht nach, ob irgendwo noch Pink oder Lila eingestellt ist.
func _screens() -> void:
	var fx: Node = (load("res://tools/hud_fixture.gd") as GDScript).new()
	add_child(fx)
	fx.build()
	for state: String in ["alles", "pause", "handy", "auftrag", "tasten", "fahndung3", "karte", "untertitel"]:
		await fx.apply(state)
		var got := [0, []]
		_look(fx, got)
		ok(got[0] > 20 and (got[1] as Array).is_empty(), "%s: %d Farben, kein Pink oder Lila %s" % [state, got[0], got[1]])
	fx.queue_free()
	await get_tree().process_frame


func _look(n: Node, got: Array) -> void:
	var cols := []
	if n is Control:
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_shadow_color", "font_outline_color", "default_color"]:
			if n.has_theme_color_override(k):
				cols.append(n.get_theme_color(k))
		for k in ["normal", "hover", "pressed", "panel", "focus", "disabled"]:
			if n.has_theme_stylebox_override(k) and n.get_theme_stylebox(k) is StyleBoxFlat:
				var b := n.get_theme_stylebox(k) as StyleBoxFlat
				cols.append_array([b.bg_color, b.border_color])
	if n is ColorRect:
		cols.append((n as ColorRect).color)
	if n is CanvasItem:
		cols.append((n as CanvasItem).modulate)
	for c: Color in cols:
		got[0] += 1
		if c.a > 0.0 and _is_pink(c):
			(got[1] as Array).append("%s %s" % [n.get_class(), c.to_html()])
	for c in n.get_children(true):
		_look(c, got)
