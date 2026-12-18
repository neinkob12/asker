class_name ShopRobberyExt
extends Node
## Überfall-Varianten (Auftrag 55), ohne das Überfall-System zu ändern: Wir hören auf `robbery_started` und `robbery_finished`
## und lesen das laufende Überfall-Objekt über `game.systems.get("crime").robbery` (nur `get`/`set` der Felder `t`, `loot`, `active`,
## `clerk`). Je Überfall wird fest aus Laden, Tag und Stunde gewürfelt, welche Varianten gelten:
##   Tresor mit Zeitschloss (`safe`): läuft langsamer, am Ende kommt zur Kassenbeute der Tresorinhalt dazu.
##   Verkäufer mit Waffe unterm Tresen (`gun`): schießt, wenn du kurz wegschaust.
##   Stiller Alarm (`silent`): der Alarm geht früh raus, ohne Ton.
##   Kamera (`camera`): Läden mit Kamera melden den Überfall nach einer Weile als `crime` (kind `camera`).

var system: Node
var game: Node
var variant := {}                       # {safe, gun, silent, camera} der laufenden Tat
var shop_id := ""
var shots := 0                          # wie oft der Verkäufer geschossen hat (Prüfskript)
var bonus_paid := 0.0
var _away := 0.0
var _silent_sent := false
var _epoch := 0                         # zählt Neues Spiel hoch: eine späte Kamera-Meldung aus dem alten Spiel verfällt


func setup(sys: Node, g: Node) -> void:
	system = sys
	game = g
	Events.on("robbery_started", _on_started)
	Events.on("robbery_finished", _on_finished)


func _exit_tree() -> void:
	Events.off("robbery_started", _on_started)
	Events.off("robbery_finished", _on_finished)


## Welche Varianten gelten für diesen Laden zu dieser Zeit? Fest gewürfelt, ohne den globalen Zufall.
static func roll(id: String, kind: String, day: int, hour: float) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s|ueberfall|%d|%d" % [id, day, int(floor(hour))])
	var cam := RandomNumberGenerator.new()
	cam.seed = hash("%s|kamera" % id)
	return {
		"safe": kind in ShopBalance.VARIANT_SAFE_KINDS and r.randf() < ShopBalance.VARIANT_SAFE_CHANCE,
		"gun": kind in ShopBalance.VARIANT_GUN_KINDS and r.randf() < ShopBalance.VARIANT_GUN_CHANCE,
		"silent": r.randf() < ShopBalance.VARIANT_SILENT_CHANCE,
		"camera": cam.randf() < ShopBalance.CAMERA_CHANCE,
	}


func _robbery() -> Object:
	var crime: Variant = game.systems.get("crime")
	if crime == null:
		return null
	var r: Variant = crime.get("robbery")
	return r as Object if r is Object else null


## Neues Spiel: laufende Varianten und noch ausstehende Kamera-Meldungen verfallen.
func reset() -> void:
	variant = {}
	_epoch += 1
	_away = 0.0
	_silent_sent = false
	bonus_paid = 0.0


func _on_started(d: Dictionary) -> void:
	variant = {}                            # eine liegengebliebene Variante gehört nie zum nächsten Überfall
	if not ShopBalance.ROBBERY_VARIANTS_ENABLED:
		return
	var s: Variant = d.get("shop")
	if s == null or not is_instance_valid(s):
		return
	shop_id = String(s.get("shop_id"))
	if system.call("shop_by_id", shop_id) != s or GameState.day < ShopBalance.VARIANTS_FROM_DAY:
		return                              # fremde Läden und die ersten Tage: ein einfacher Überfall
	variant = roll(shop_id, String(s.get("kind")), GameState.day, GameState.hour)
	_away = 0.0
	_silent_sent = false
	bonus_paid = 0.0
	if bool(variant["safe"]):
		GameState.toast.emit("Tresor mit Zeitschloss – das dauert länger, bringt aber mehr.", "warn")
	if bool(variant["gun"]):
		GameState.toast.emit("Der Verkäufer hat etwas unterm Tresen. Schau nicht weg!", "warn")


func _on_finished(d: Dictionary) -> void:
	if variant.is_empty():
		return
	var s: Variant = d.get("shop")
	var loot := float(d.get("loot", 0.0))
	if bool(d.get("success", false)) and bool(variant["safe"]) and loot > 0.0:
		bonus_paid = roundf(loot * (ShopBalance.SAFE_LOOT_MULT - 1.0))
		GameState.add_dirty(bonus_paid)
		GameState.toast.emit("Tresor offen: +%s" % ShopWare.euro(bonus_paid), "gain")
	if bool(variant["camera"]) and s != null and is_instance_valid(s):
		var pos: Vector3 = s.get("door_pos")
		var epoch := _epoch
		get_tree().create_timer(ShopBalance.CAMERA_DELAY).timeout.connect(func() -> void:
			if epoch == _epoch:
				Events.send("crime", {"kind": "camera", "pos": pos, "severity": ShopBalance.CAMERA_SEVERITY}))
	variant = {}


func _physics_process(delta: float) -> void:
	if variant.is_empty():
		return
	var rob := _robbery()
	if rob == null or not bool(rob.get("active")):
		return
	if bool(variant["safe"]):
		rob.set("t", float(rob.get("t")) - delta * ShopBalance.SAFE_SLOW)
	if bool(variant["silent"]) and not _silent_sent and float(rob.get("t")) >= ShopBalance.SILENT_ALARM_AT:
		_silent_sent = true
		var s: Variant = rob.get("shop")
		if s != null and is_instance_valid(s):
			Events.send("alarm", {"pos": s.get("door_pos"), "shop": s, "silent": true})
			rob.set("alarm_sent", true)         # der Verkäufer löst nicht noch einmal laut aus
	if bool(variant["gun"]):
		var clerk: Variant = rob.get("clerk")
		if clerk == null or not is_instance_valid(clerk):
			return
		var cam: Camera3D = game.player.camera
		var to: Vector3 = (clerk as Node3D).global_position + Vector3(0, 1.3, 0) - cam.global_position
		var ang := rad_to_deg((-cam.global_transform.basis.z).angle_to(to))
		if ang > 62.0:
			_away += delta
			if _away >= ShopBalance.GUN_REACT_AFTER:
				_away = -3.0                      # nach dem Schuss kurz Ruhe
				shots += 1
				Sfx.play("alert", -6.0)
				game.player.take_damage(ShopBalance.GUN_DAMAGE, (clerk as Node3D).global_position)
				GameState.toast.emit("Der Verkäufer schießt auf dich!", "bad")
		elif _away > 0.0:
			_away = maxf(_away - delta, 0.0)
