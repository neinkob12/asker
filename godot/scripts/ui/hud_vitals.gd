class_name HudVitals
extends Control
## Gesundheit und Ausdauer (und Weste, sobald es eine gibt) als schmale Balken direkt unter der Karte (Auftrag 56, Strang hud).
## Ein Verlust läuft als heller Rest nach, unter 25 % pulsiert der Balken rot.

const H := 7.0
const GAP := 7.0

var health := 1.0
var stamina := 1.0
var armor := -1.0                    # unter 0: gibt es nicht
var _ghost := 1.0                    # nachlaufender Rest
var _t := 0.0
var _key := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(300, 12)


func _process(delta: float) -> void:
	_t += delta
	if _ghost > health:
		_ghost = move_toward(_ghost, health, delta * 0.35)
	else:
		_ghost = health
	var key := "%.3f %.3f %.3f %.3f %d" % [health, stamina, armor, _ghost, int(_t * 20.0) if health < 0.25 else 0]
	if key != _key:
		_key = key
		queue_redraw()


func _draw() -> void:
	var w := size.x - 3.0
	var parts := 3 if armor >= 0.0 else 2
	var first := (w - GAP * (parts - 1)) * (0.6 if parts == 2 else 0.5)
	var rest := (w - first - GAP * (parts - 1)) / (parts - 1)
	var r := Rect2(0, 2, first, H)
	var col := UiStyle.HEALTH
	if health < 0.25:
		col = UiStyle.DANGER.lerp(Color(1, 0.75, 0.7), 0.5 + 0.5 * sin(_t * 9.0))
	elif health < 0.5:
		col = UiStyle.HEALTH.lerp(UiStyle.DIRTY, (0.5 - health) * 4.0)
	UiStyle.draw_bar(self, r, _ghost, Color(1, 0.9, 0.86, 0.75))
	if health > 0.004:
		draw_colored_polygon(UiStyle.slab(Rect2(r.position, Vector2(r.size.x * health, H)), 3.0), col)
	var x := first + GAP
	if armor >= 0.0:
		UiStyle.draw_bar(self, Rect2(x, 2, rest, H), armor, UiStyle.ARMOR)
		x += rest + GAP
	UiStyle.draw_bar(self, Rect2(x, 2, rest, H), stamina, UiStyle.STAMINA)
