extends SceneTree
## Prüfung des Handels (Auftrag 56, Strang `handel`): Regeln (Sorten, Kunden, Lieferanten, Markt, Bestellungen, Speichern) und dann im
## echten Spiel (ohne Verkehr, Bahn und Läden): Handy, Verabredung, Ablage, Lieferanten, Lager, Aufträge, Schulden, Streife.
##   godot --headless --path godot --script res://tools/check_deal.gd [-- --rules]   (--rules: nur die Regeln, Sekunden)

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await process_frame
	var c = load("res://tools/deal_checks.gd").new()
	await c.run(self, OS.get_cmdline_user_args().has("--rules"))
	print("\n%d Prüfungen, %d Fehler" % [c.checks, c.failures])
	quit(1 if c.failures > 0 else 0)
