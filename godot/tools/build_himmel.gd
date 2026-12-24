extends SceneTree
## Zweiter Schritt von tools/build_himmel.py: legt die gepackten Halbkugeln (BC6H mit Mipmaps) nach assets/platz/licht/.


func _initialize() -> void:
	var dir := "/tmp/himmel"
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--ordner="):
			dir = String(a).trim_prefix("--ordner=")
	DirAccess.make_dir_recursive_absolute("res://assets/platz/licht")
	for key: String in ["tag", "gold", "blau", "nacht", "grau"]:
		var img := Image.create_from_data(4096, 1024, true, Image.FORMAT_BPTC_RGBFU, FileAccess.get_file_as_bytes(dir + "/" + key + ".raw"))
		var path := "res://assets/platz/licht/himmel_%s.res" % key
		print(key, " ", error_string(ResourceSaver.save(ImageTexture.create_from_image(img), path, ResourceSaver.FLAG_COMPRESS)),
				" ", FileAccess.get_file_as_bytes(path).size() / 1024, " KB")
	quit()
