class_name Panic
extends Node
## Schüsse in Hörweite: Passanten und Kunden rennen weg (Auftrag 54). Hört auf `weapon_fired` (Spieler und Polizei), nimmt die
## Lautstärke der Waffe als Hörweite und gibt jedem Passanten eine kleine Reaktionszeit nach Abstand (`PANIC_DELAY_MAX`).
## Verkäufer, Hein, der Waffenhändler und Polizisten bleiben, wo sie sind (das regelt `Pedestrian.panic`).

var scared := 0                  # wie viele Passanten seit dem Start losgerannt sind (Prüfskripte)


func _ready() -> void:
	Events.on("weapon_fired", _on_fired)


func _exit_tree() -> void:
	Events.off("weapon_fired", _on_fired)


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
