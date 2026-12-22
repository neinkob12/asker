extends SceneTree
## Bilder der Handels-Oberfläche ohne die Stadt (Auftrag 56), Sekunden statt Minuten:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver vulkan --resolution 1280x720 \
##     --script res://tools/shot_deal.gd -- --ordner=/abs/pfad [--nur=hein,verhandlung,chats,…]

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	await process_frame
	var dir := "user://"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ordner="):
			dir = a.substr(9)
		elif a.begins_with("--nur="):
			only = a.substr(6)
	DirAccess.make_dir_recursive_absolute(dir)
	await load("res://tools/deal_shots.gd").new().run(self, dir, only.split(",", false))
	quit(0)
