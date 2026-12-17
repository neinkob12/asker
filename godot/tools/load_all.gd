extends SceneTree
## Lädt jedes Skript unter res://scripts (auch in Unterordnern) neu. Mit `-d` (lokaler Debugger) gibt die Engine dabei alle
## GDScript-Warnungen aus, die der Spieler sonst im Debugger sieht (Zeilenangabe inklusive). Aufruf siehe tools/check_log.sh.

var loaded := 0


func _initialize() -> void:
	_load_dir("res://scripts")
	print("%d Skripte geladen" % loaded)
	quit()


func _load_dir(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			ResourceLoader.load(dir + "/" + f, "", ResourceLoader.CACHE_MODE_IGNORE)
			loaded += 1
	for d in DirAccess.get_directories_at(dir):
		_load_dir(dir + "/" + d)
