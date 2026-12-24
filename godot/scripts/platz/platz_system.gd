extends Node
## Vorzeige-Platz (Auftrag 68, docs/platz.md): lädt die vier Teile und schaltet sie gemeinsam um. Jeder Teil darf fehlen und kennt die
## anderen nicht. Er kann haben:
##   setup(sys: Node)            einmal beim Laden, danach folgt immer `apply`
##   apply(on: bool)             neues Bild an oder aus; muss beliebig oft hin und her gehen
##   tick(delta: float)          jedes Bild
## Nur einzelne Teile: `-- --platz=licht,figuren`; aus: `-- --platz=0`.

const PARTS := {
	"licht": "res://scripts/platz/licht.gd",         # Licht, Himmel, Farbkurve, Kantenglättung, Regen, Spiegelung
	"figuren": "res://scripts/platz/figuren.gd",     # realistische Leute
	"natur": "res://scripts/platz/natur.gd",         # Bäume, Hecken, Autos, Zweiräder, Bahn
	"strasse": "res://scripts/platz/strasse.gd",     # Boden, Häuser, Fenster, Schaufenster, Straßenmöbel
}

var game: Node
var parts := {}                                      # Kurzname -> Node
var _ticks: Array[Node] = []
var _shown := false


func setup(g: Node) -> void:
	game = g
	var want := String(g.args.get("platz", "1"))
	PlatzLook.wanted = want != "0"
	_read_quality()
	PlatzLook.push()
	_shown = PlatzLook.on()
	for key: String in PARTS:
		if want != "0" and want != "1" and not want.split(",").has(key):
			continue
		if not ResourceLoader.exists(PARTS[key]):
			continue
		var script := load(PARTS[key]) as GDScript
		if script == null:
			push_warning("Vorzeige-Platz: Teil lässt sich nicht laden: %s" % key)
			continue
		var node: Node = script.new()
		node.name = "Platz_%s" % key
		add_child(node)
		parts[key] = node
		if node.has_method("setup"):
			await node.call("setup", self)
		if node.has_method("apply"):
			node.call("apply", _shown)
		if node.has_method("tick"):
			_ticks.append(node)
	g.menus.add_pause_toggle("Vorzeige-Platz", func() -> int: return 1 if PlatzLook.wanted else 0, func(v: int) -> void: switch(v == 1), ["aus", "an"])


func switch(v: bool) -> void:
	PlatzLook.wanted = v
	_refresh()


func _process(delta: float) -> void:
	if _read_quality():
		_refresh()
	for n in _ticks:
		n.call("tick", delta)


## Liest die Güte der Grafikstufe; wahr, wenn sie sich geändert hat.
func _read_quality() -> bool:
	if GraphicsLevel.current == null:
		return false
	var q := int(GraphicsLevel.LADDER[GraphicsLevel.current.step]["guete"])
	if q == PlatzLook.quality:
		return false
	PlatzLook.quality = q
	return true


## Sagt allen Teilen Bescheid; auch ein Wechsel zwischen hoch und mittel kommt an (`PlatzLook.quality`).
func _refresh() -> void:
	PlatzLook.push()
	_shown = PlatzLook.on()
	for key: String in parts:
		if parts[key].has_method("apply"):
			parts[key].call("apply", _shown)
