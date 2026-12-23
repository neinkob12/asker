class_name WheelieShow
extends Node
## Alles um den Wheelie des Spielers herum (Auftrag 66): Anzeige, Hinweis beim ersten Mal, Klang beim Aufsetzen, Bestleistung je Fahrzeug
## im Spielstand (Abschnitt `wheelie`). Die Rechnung steht in `BikeWheelie`; `Riding` ruft `follow` nach jedem Schritt.

const SECTION := "wheelie"
const MIN_TIME := 0.6                # kürzere Hopser zählen nicht als Bestleistung

var hud: Node
var view: HudWheelie
var best := {}                       # Art -> [Zeit, Strecke]
var told := false                    # der Hinweis kam schon
var _tell := -1.0
var _top := Vector2.ZERO


func setup(hud_node: Node) -> void:
	name = "Hinterrad"
	hud = hud_node
	_reset()
	GameState.register_section(SECTION, _save, _load, _reset)
	if hud is CanvasLayer or hud is Control:
		view = HudWheelie.new()
		hud.add_child(view)
		view.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		view.offset_right = -UiStyle.MARGIN
		view.offset_left = view.offset_right - HudWheelie.SIZE.x
		view.offset_bottom = -UiStyle.MARGIN - 104.0
		view.offset_top = view.offset_bottom - HudWheelie.SIZE.y


func mounted() -> void:
	_tell = 2.0 if not told else -1.0


func gone() -> void:
	_tell = -1.0
	if view != null:
		view.left = minf(view.left, 0.8)


func follow(w: TwoWheeler, delta: float) -> void:
	var o := w.wheelie
	if _tell > 0.0 and w.speed > 1.5:
		_tell -= delta
		if _tell <= 0.0:
			told = true
			if hud != null:
				hud.toast("Strg halten und Gas geben: aufs Hinterrad. Mit A und D ausbalancieren.", "info")
	var rec: Array = best[w.kind]
	if o.time > 0.0:
		told = true
		_tell = -1.0
		_top = Vector2(o.time, o.dist)
		if view != null:
			view.time = o.time
			view.dist = o.dist
			view.best = Vector2(rec[0], rec[1])
			view.record = o.time > MIN_TIME and rec[0] > 0.0 and o.time > float(rec[0])
			view.angle = clampf(o.angle / float(o.spec["fall"]), 0.0, 1.0)
			view.mark = float(o.spec["balance"]) / float(o.spec["fall"])
			view.left = 2.2
	elif view != null and view.left > 0.0:
		view.angle = 0.0
	if o.landed > 0.4:
		Sfx.play("land", clampf(-14.0 + o.landed * 3.5, -14.0, -1.0))
		if o.wobble > 0.4:
			Sfx.play("thud", -6.0)
	if o.ended.x > 0.0:
		_finish(w.kind, o.ended)


## Vorbei, auch durch einen Sturz: zählt die Leistung? Zeit und Strecke sind je für sich die besten.
func _finish(kind: String, got: Vector2) -> void:
	if got.x < MIN_TIME:
		return
	var rec: Array = best[kind]
	var better := got.x > float(rec[0])
	best[kind] = [snappedf(maxf(got.x, rec[0]), 0.01), snappedf(maxf(got.y, rec[1]), 0.1)]
	Events.send("wheelie_done", {"kind": kind, "time": got.x, "distance": got.y, "best": better})


func crashed(w: TwoWheeler) -> void:
	if w.wheelie.time > 0.0:
		_finish(w.kind, Vector2(w.wheelie.time, w.wheelie.dist))


func _save() -> Dictionary:
	return {"best": best.duplicate(true), "told": told}


func _load(d: Dictionary) -> void:
	_reset()
	told = bool(d.get("told", false))
	var b: Variant = d.get("best", {})
	if b is Dictionary:
		for k: String in best:
			var v: Variant = b.get(k)
			if v is Array and v.size() == 2:
				best[k] = [clampf(float(v[0]), 0.0, 3600.0), clampf(float(v[1]), 0.0, 100000.0)]


func _reset() -> void:
	told = false
	for k: String in BikeWheelie.KINDS:
		best[k] = [0.0, 0.0]
