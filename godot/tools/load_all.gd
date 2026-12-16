extends SceneTree
## Lädt jedes Skript unter res://scripts neu. Mit `-d` (lokaler Debugger) gibt die Engine dabei alle GDScript-Warnungen
## aus, die der Spieler sonst im Debugger sieht (Zeilenangabe inklusive). Aufruf siehe tools/check_log.sh.


func _initialize() -> void:
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			ResourceLoader.load("res://scripts/" + f, "", ResourceLoader.CACHE_MODE_IGNORE)
	quit()
