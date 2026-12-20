extends SceneTree
## Prüfung Laden-Überfall „Kasse“ (rob2): jede Ladenart hat eine Beute zwischen 300 und 1000 €, die Spanne ist sauber,
## und die Stellwerte für Kasse und Geldbörse sind gesetzt. Aufruf: godot --headless --path godot --script tools/check_till.gd

func _init() -> void:
	var n := 0
	var fails := 0
	print("Kasse")
	for kind in CrimeBalance.LOOT:
		var r: Array = CrimeBalance.LOOT[kind]
		n += 1
		if float(r[0]) < 300.0 or float(r[1]) > 1000.0 or float(r[0]) > float(r[1]):
			fails += 1
			print("  FEHLER %s: %s" % [kind, str(r)])
	print("  Ladenarten mit 300 bis 1000 €: %d" % n)
	var stell := CrimeBalance.TILL_REACH > 0.0 and CrimeBalance.TILL_OPEN_TIME > 0.0 and CrimeBalance.TILL_PICK_RANGE == 2.5 \
		and CrimeBalance.TILL_PILE_LIFETIME > CrimeBalance.TILL_OPEN_TIME
	n += 1
	if not stell:
		fails += 1
		print("  FEHLER Stellwerte der Kasse")
	n += 1
	if CrimeBalance.WALLET_REACH_TIME <= 0.0:
		fails += 1
		print("  FEHLER Geldbörse: Greifzeit fehlt")
	print("%d Prüfungen, %d Fehler" % [n, fails])
	quit(1 if fails > 0 else 0)
