class_name SaveStore
extends RefCounted
## Spielstände als Dateien (Auftrag 56, Beschreibung: docs/spielstaende.md): Orte, sicheres Schreiben über eine Zwischendatei, Lesen mit
## Prüfung und verständlicher Meldung, Fassungen und Umwandlung alter Stände. Keine Spielregeln, keine Oberfläche.

const VERSION := 2
const SLOTS := 6                                          # eigene Plätze
const SHIPPED_DIR := "res://data/saves/"                  # mitgelieferte Testspielstände (Werkzeug: tools/build_saves.gd)
const IMAGE_SIZE := Vector2i(384, 216)

static var dir := "user://saves/"                         # Prüfskripte setzen einen eigenen Ordner
static var _task := -1                                    # laufendes Schreiben im Hintergrund
static var last_error := ""


# ====================================================================================================== Orte

static func slot_path(n: int) -> String:
	return dir + "slot_%d.json" % n


## Der automatische Stand eines Testspielstands; der eigene (`GameState.save_path`) bleibt dabei unberührt.
static func test_path() -> String:
	return dir + "testlauf.json"


## Der automatische Stand des vorigen Laufs: Wer ein neues Spiel beginnt, verliert den alten nicht.
static func previous_path(own: String) -> String:
	return own.get_basename() + "_vorher.json"


static func image_path(path: String) -> String:
	return path.get_basename() + ".jpg"


# ====================================================================================================== Schreiben

## Schreibt erst eine Zwischendatei und tauscht sie dann aus: Bricht das Schreiben ab, bleibt der alte Stand heil. Die vorige Fassung
## liegt danach als `.bak` daneben. "" = hat geklappt, sonst eine Meldung für den Spieler.
static func write(path: String, data: Dictionary) -> String:
	finish()
	return _write_text(path, data)


## Wie `write`, aber im Hintergrund (automatisches Speichern ohne Ruckler). `data` darf niemand mehr ändern. `picture` darf fehlen.
static func write_later(path: String, data: Dictionary, picture: Image = null) -> void:
	finish()
	_task = WorkerThreadPool.add_task(func() -> void:
		last_error = _write_text(path, data)
		if picture != null and last_error == "":
			write_image(path, picture), false, "Speichern")


## Wartet auf ein laufendes Schreiben (vor jedem Lesen, Schreiben und Beenden).
static func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func busy() -> bool:
	return _task >= 0 and not WorkerThreadPool.is_task_completed(_task)


static func _write_text(path: String, data: Dictionary) -> String:
	var folder := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder) != OK:
		return "Der Ordner für Spielstände lässt sich nicht anlegen."
	var tmp := path + ".tmp"
	var text := JSON.stringify(data, "\t", true, true)      # volle Genauigkeit: zweimal gespeichert ist gleich gespeichert
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "Der Spielstand lässt sich nicht schreiben. Ist die Platte voll?"
	f.store_string(text)
	f.flush()
	var bad := f.get_error() != OK
	f.close()
	if bad or FileAccess.get_file_as_bytes(tmp).size() != text.to_utf8_buffer().size():
		DirAccess.remove_absolute(tmp)
		return "Der Spielstand wurde nicht vollständig geschrieben. Ist die Platte voll?"
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(path + ".bak")
		DirAccess.rename_absolute(path, path + ".bak")
	if DirAccess.rename_absolute(tmp, path) != OK:
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.rename_absolute(path + ".bak", path)
		return "Der Spielstand lässt sich nicht ersetzen."
	return ""


static func write_image(path: String, picture: Image) -> void:
	if picture == null or picture.is_empty():
		return
	var img := picture.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	if img.get_size() != IMAGE_SIZE:
		# auf 16:9 zuschneiden, dann verkleinern
		var want := float(IMAGE_SIZE.x) / float(IMAGE_SIZE.y)
		var w := mini(img.get_width(), int(img.get_height() * want))
		var h := mini(img.get_height(), int(img.get_width() / want))
		img = img.get_region(Rect2i(floori((img.get_width() - w) * 0.5), floori((img.get_height() - h) * 0.5), w, h))
		img.resize(IMAGE_SIZE.x, IMAGE_SIZE.y, Image.INTERPOLATE_BILINEAR)
	img.save_jpg(image_path(path), 0.82)


static func delete(path: String) -> void:
	finish()
	for p: String in [path, path + ".bak", path + ".tmp", image_path(path)]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Kopie eines Stands samt Bild (für den vorigen Lauf).
static func copy(from: String, to: String) -> void:
	finish()
	if not FileAccess.file_exists(from):
		return
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	DirAccess.copy_absolute(from, to)
	if FileAccess.file_exists(image_path(from)):
		DirAccess.copy_absolute(image_path(from), image_path(to))
	elif FileAccess.file_exists(image_path(to)):
		DirAccess.remove_absolute(image_path(to))


# ====================================================================================================== Lesen

## {ok, error, data, backup}. Eine kaputte Datei wird durch ihre `.bak` ersetzt, wenn die heil ist (`backup` true). `error` ist ein Satz
## für den Spieler, die Datei bleibt liegen, wie sie ist.
static func read(path: String) -> Dictionary:
	finish()
	var first := _read_one(path)
	if first["ok"] or first.get("newer", false):
		return first
	var bak := path + ".bak"
	if FileAccess.file_exists(bak):
		var second := _read_one(bak)
		if second["ok"]:
			second["backup"] = true
			second["error"] = "Der Spielstand war beschädigt. Geladen ist die Fassung davor."
			return second
	return first


static func _read_one(path: String) -> Dictionary:
	var out := {"ok": false, "error": "", "data": {}, "backup": false, "newer": false}
	if not FileAccess.file_exists(path):
		out["error"] = "Den Spielstand gibt es nicht mehr."
		return out
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		out["error"] = "Der Spielstand lässt sich nicht öffnen."
		return out
	var bytes := f.get_buffer(f.get_length())
	f.close()
	if bytes.is_empty():
		out["error"] = "Der Spielstand ist leer."
		return out
	if bytes.has(0):                                      # eine Textdatei ohne Nullbytes; sonst meldet die Engine jedes einzeln
		out["error"] = "Der Spielstand ist beschädigt und lässt sich nicht lesen."
		return out
	var json := JSON.new()                                # `parse` statt `parse_string`: kein roter Fehler im Protokoll
	if json.parse(bytes.get_string_from_utf8()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		out["error"] = "Der Spielstand ist beschädigt und lässt sich nicht lesen."
		return out
	var d: Dictionary = json.data
	var v: Variant = d.get("version", 1)
	if not (v is float or v is int) or not is_finite(float(v)) or float(v) < 1.0 or not (d.has("dirty") and d.has("hour")):
		out["error"] = "Das ist kein Spielstand von Köln Tycoon."
		return out
	if int(v) > VERSION:
		out["error"] = "Der Spielstand stammt aus einer neueren Fassung des Spiels. Hol dir die neueste, dann lädt er."
		out["newer"] = true
		return out
	out["data"] = upgrade(d)
	out["ok"] = true
	return out


## Bringt einen älteren Stand Schritt für Schritt auf die heutige Fassung.
static func upgrade(d: Dictionary) -> Dictionary:
	var v := int(d.get("version", 1))
	if v < 2:
		# Fassung 1 (bis 21.12.2026): kein Lauf, kein Abschnitt „world“. Die Beschreibung der Polizei nannte ein Auto nach seiner
		# Nummer im Arbeitsspeicher; die gibt es nach dem Laden nicht mehr.
		var sec: Variant = d.get("sections", {})
		if sec is Dictionary and sec.get("wanted") is Dictionary:
			var desc: Variant = sec["wanted"].get("description")
			if desc is Dictionary and String(str(desc.get("key", ""))).begins_with("veh:"):
				desc["key"] = "gone"
	d["version"] = VERSION
	return d


## Gleicht geladene Daten mit der Form ab, die ein System heute selbst speichert: Felder vom falschen Typ und unendliche Zahlen fallen
## weg (das System nimmt dann seinen Standardwert), unbekannte bleiben. So kommt eine kaputte Datei nie bis in die Spielregeln.
static func fit(data: Variant, shape: Variant) -> Variant:
	if shape is Dictionary:
		var out := {}
		if not data is Dictionary:
			return out
		for k: Variant in data:
			var val: Variant = data[k]
			if not sane(val):
				continue
			if shape.has(k) and shape[k] != null:
				if not same_kind(val, shape[k]):
					continue
				val = fit(val, shape[k])
			out[k] = val
		return out
	return data


static func same_kind(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return true
	return typeof(a) == typeof(b)


## Keine unendlichen Zahlen, keine Ortsangabe mit zu wenig Zahlen, keine Leerstelle.
static func sane(v: Variant, key := "") -> bool:
	if v == null:
		return false
	if v is float:
		return is_finite(v) and absf(v) < 1.0e15
	if v is Array:
		if key == "pos" and v.size() < 2:
			return false
		for e: Variant in v:
			if not sane(e):
				return false
	return true


# ====================================================================================================== Kopf

## Was die Ladeseite zeigt, ohne den Stand zu laden: {ok, error, title, day, weekday, hour, place, dirty, clean, grams, saved_at, test}.
static func head(path: String) -> Dictionary:
	var r := read(path)
	if not r["ok"]:
		return {"ok": false, "error": r["error"]}
	var d: Dictionary = r["data"]
	var m: Dictionary = d["meta"] if d.get("meta") is Dictionary else {}
	var grams := 0
	if d.get("stock") is Dictionary:
		for k: Variant in d["stock"]:
			grams += int(num(d["stock"], k))
	return {
		"ok": true, "error": "", "title": str(m.get("title", "")), "text": str(m.get("text", "")), "place": str(m.get("place", "")),
		"day": int(num(d, "day")), "weekday": int(num(d, "weekday")), "hour": num(d, "hour"),
		"dirty": num(d, "dirty"), "clean": num(d, "clean"), "grams": grams,
		"saved_at": int(num(m, "saved_at", float(FileAccess.get_modified_time(path)))), "test": str(d.get("test", "")), "run": str(d.get("run", "")),
	}


static func num(d: Dictionary, key: Variant, fallback := 0.0) -> float:
	var v: Variant = d.get(key, fallback)
	return float(v) if (v is float or v is int) and is_finite(float(v)) else fallback


## Bild zu einem Stand oder null.
static func image(path: String) -> Texture2D:
	var p := image_path(path)
	if p.begins_with("res://"):
		return load(p) as Texture2D if ResourceLoader.exists(p) else null
	if not FileAccess.file_exists(p):
		return null
	var img := Image.new()
	if img.load_jpg_from_buffer(FileAccess.get_file_as_bytes(p)) != OK:
		return null
	return ImageTexture.create_from_image(img)


## Die mitgelieferten Stände in fester Reihenfolge (Datei `index.json` neben ihnen): [{id, title, text, path}].
static func shipped() -> Array:
	var out: Array = []
	var file := SHIPPED_DIR + "index.json"
	if not FileAccess.file_exists(file):
		return out
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if list is Array:
		for e: Variant in list:
			if e is Dictionary and FileAccess.file_exists(SHIPPED_DIR + str(e.get("id", "")) + ".json"):
				out.append({"id": str(e["id"]), "title": str(e.get("title", "")), "text": str(e.get("text", "")), "path": SHIPPED_DIR + str(e["id"]) + ".json"})
	return out
