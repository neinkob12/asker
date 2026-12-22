extends SceneTree
## Balancing des Handels (Auftrag 56): Ein Bot (`deal_bot.gd`) spielt den Handel ohne Welt durch und druckt alle zehn Minuten eine Zeile.
##   godot --headless --path godot --script res://tools/sim_deal.gd -- --minutes=120 --seeds=4 [--quiet] [--only=jobs|corner|orders]
## `--only` spielt nur einen Weg (Aufträge, Ecke, Bestellungen) und zeigt, was er allein einbringt.


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await process_frame
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=")
		arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	load("res://tools/deal_bot.gd").new().run(root, arg)
	quit(0)
