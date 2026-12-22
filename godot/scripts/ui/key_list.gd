class_name KeyList
extends HBoxContainer
## Tastenliste in zwei Spalten mit gezeichneten Tasten (Auftrag 56, Strang hud). Liest denselben Text wie bisher: je Zeile „Taste   Wirkung“,
## mehrere Paare in einer Zeile mit mindestens fünf Leerzeichen dazwischen.

const KEY_WIDTH := 190.0
const COLUMN := 520.0
const ROW := 27.0


static func parse(text: String) -> Array:
	var gap := RegEx.create_from_string("\\s{5,}")
	var split := RegEx.create_from_string("^(.*?)\\s{2,}(.+)$")
	var out: Array = []
	for line in text.split("\n", false):
		for part in gap.sub(line, "\t", true).split("\t", false):
			var m := split.search(part)
			if m == null:
				out.append(["", part])
			elif m.get_string(1).length() > 22 and not m.get_string(1).contains(" / "):                          # keine Taste, sondern ein Satz: der steht vorn im Text
				var words := m.get_string(1).split(" ", true, 1)
				out.append([words[0], "%s: %s" % [words[1], m.get_string(2)]])
			else:
				out.append([m.get_string(1), m.get_string(2)])
	return out


func _init(text: String) -> void:
	add_theme_constant_override("separation", 26)
	var rows := parse(text)
	var lines := 0                                   # Spalten nach Höhe teilen, lange Zeilen brechen um
	for r in rows:
		lines += _lines_of(r)
	var half := 0
	var seen := 0
	while half < rows.size() and seen < lines / 2.0:
		seen += _lines_of(rows[half])
		half += 1
	for c in 2:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		add_child(v)
		for r in (rows.slice(0, half) if c == 0 else rows.slice(half)):
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 12)
			h.add_child(Cap.new(String(r[0])))
			var l := UiStyle.text(String(r[1]), 17, UiStyle.WHITE)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(COLUMN - KEY_WIDTH - 12.0, 0)
			h.add_child(l)
			v.add_child(h)


static func _lines_of(r: Array) -> int:
	return ceili(UiStyle.text_width(String(r[1]), 17) / (COLUMN - KEY_WIDTH - 12.0))


## Die Taste rechtsbündig; „Alt + A/D/W/S“ und „C / Bild hoch“ werden einzelne Kappen.
class Cap extends Control:
	var keys: PackedStringArray

	func _init(text: String) -> void:
		keys = PackedStringArray()
		for k in text.replace("W A S D", "WASD").split(" / ", false):
			keys.append(k)
		custom_minimum_size = Vector2(KEY_WIDTH, ROW)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var x := size.x
		for i in range(keys.size() - 1, -1, -1):
			var w := maxf(22.0, UiStyle.text_width(keys[i], 14, UiStyle.F.NUM) + 22.0 * 0.54)
			x -= w
			UiPrompt.draw_key(self, Vector2(x, 2), keys[i], 22.0)
			x -= 5.0
