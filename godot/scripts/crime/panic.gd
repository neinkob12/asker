class_name Panic
extends Node
## Schüsse in Hörweite: Passanten und Kunden rennen weg (Auftrag 54). Hört auf `weapon_fired` (Spieler und Polizei), nimmt die
## Lautstärke der Waffe als Hörweite und gibt jedem Passanten eine kleine Reaktionszeit nach Abstand (`PANIC_DELAY_MAX`).
## Verkäufer, Hein, der Waffenhändler und Polizisten bleiben, wo sie sind (das regelt `Pedestrian.panic`).

var scared := 0                  # wie viele Passanten seit dem Start losgerannt sind (Prüfskripte)
var neighbours := 0              # wie viele wegen eines Hilferufs losgerannt sind (Auftrag 55)
var voice: CryVoice              # der Schrei (Auftrag 55), nur mit `GoreBalance.CRY_SOUND`
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	Events.on("weapon_fired", _on_fired)
	Events.on("ped_cry", _on_cry)
	_rng.seed = GoreBalance.SEED + 3
	if GoreBalance.ENABLED and GoreBalance.CRY_SOUND:
		voice = CryVoice.new()
		voice.name = "CryVoice"
		add_child(voice)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_fired)
	Events.off("ped_cry", _on_cry)


## Hilferuf eines Getroffenen (`ped_cry`, nur ein kurzer Laut): Umstehende rennen mit einer Chance weg (die Polizei bleibt,
## das regelt `Pedestrian.panic`), nach Abstand verzögert. Wer schon flieht, liegt oder tot ist, bleibt unberührt.
func _on_cry(d: Dictionary) -> void:
	if not GoreBalance.ENABLED:
		return
	var pos: Vector3 = d["pos"]
	if voice != null:
		voice.play(pos + Vector3(0, 1.4, 0), String(d.get("kind", "help")))
	var crier: Object = d.get("ped")
	var range_m := minf(float(d.get("range", GoreBalance.CRY_RANGE)), GoreBalance.NEIGHBOUR_RANGE)
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped == crier or ped.dead:
			continue
		var dist := ped.global_position.distance_to(pos)
		if dist > range_m or _rng.randf() > GoreBalance.NEIGHBOUR_FLEE_CHANCE:
			continue
		neighbours += 1
		var delay := clampf(dist / range_m, 0.0, 1.0) * GoreBalance.NEIGHBOUR_DELAY_MAX
		if delay < 0.05:
			ped.panic(pos)
		else:
			var nid := ped.get_instance_id()
			get_tree().create_timer(delay).timeout.connect(func() -> void:
				var near := instance_from_id(nid) as Pedestrian
				if near != null:
					near.panic(pos))


func _on_fired(d: Dictionary) -> void:
	var pos: Vector3 = d["pos"]
	var loud := float(d.get("loudness", WeaponDefs.get_def(String(d.get("weapon", "pistol"))).get("loudness", 60.0)))
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.dead:
			continue
		var dist := ped.global_position.distance_to(pos)
		if dist > loud:
			continue
		var delay := clampf(dist / loud, 0.0, 1.0) * CrimeBalance.PANIC_DELAY_MAX
		scared += 1
		if delay < 0.05:
			ped.panic(pos)
		else:
			var pid := ped.get_instance_id()
			get_tree().create_timer(delay).timeout.connect(func() -> void:
				var q := instance_from_id(pid) as Pedestrian             # über die Kennung: ein inzwischen freigegebener Passant ist null (kein Engine-Fehler)
				if q != null:
					q.panic(pos))
