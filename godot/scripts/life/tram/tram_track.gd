extends RefCounted
## Ein Gleis der Stadtbahn: Mittellinie als Linienzug mit Bogenlänge `s` (Meter vom Anfang des Auslaufs). Reine Daten und
## Geometrie, kein Szenenbaum. Daten aus data/tram.json (tools/build_tram.py), Koordinaten wie `WorldBuilder.at` (x, Höhe, z).
## Vor dem ersten und hinter dem letzten Punkt wird gerade verlängert, damit Wagenteile am Rand nie ins Leere greifen.

const SAMPLE := 2.0                  # Abstand der Stützpunkte für die Suche nach dem nächsten Punkt

var id := 0
var name := ""
var length := 0.0
var ext := 0.0                       # Auslauf an beiden Enden (Karte liegt zwischen ext und length - ext)
var points := PackedVector3Array()
var s_at := PackedFloat32Array()     # Bogenlänge an jedem Punkt
var stop_s := 0.0                    # Strecke s der Zugspitze, wenn der Zug am Bahnsteig steht
var platform := Vector2.ZERO         # Bahnsteig von .. bis (s)
var stops: Array = []                # alle Halte in Fahrtrichtung (Auftrag 56): {s, a, b, name, side} (side +1 = Bahnsteig rechts der Fahrtrichtung); `stop_s` und `platform` sind der Haupthalt
var main_stop := 0                   # Index des Haupthalts in `stops`
var vlim := PackedFloat32Array()     # Tempo-Grenze je speed_step
var cap := PackedFloat32Array()      # Höchsttempo je speed_step, so dass man vor jeder langsamen Stelle noch bremsen kann
var speed_step := 2.0
var rail_y := 0.045
var _samples := PackedVector3Array() # dichte Linie (SAMPLE) für die Suche
var _seg_at := PackedInt32Array()    # Meter -> Segment (`_build_seg_index`)
var _seg_from := 0.0
var _grid := {}                      # Zelle (Vector2i, 8 m) -> Array der Indizes in _samples


static func load_all(path: String, plan_brake := 0.8) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return []
	var out := []
	for t in data.get("tracks", []):
		var trn := new()
		trn._init_from(t, float(data.get("rail_y", 0.045)), plan_brake)
		out.append(trn)
	return out


func _init_from(t: Dictionary, ry: float, plan_brake: float) -> void:
	rail_y = ry
	id = int(t["id"])
	name = String(t.get("name", str(id)))
	length = float(t["length"])
	ext = float(t["ext"])
	stop_s = float(t["stop_s"])
	var pl: Array = t.get("platform", [0.0, 0.0])
	platform = Vector2(float(pl[0]), float(pl[1]))
	for st in t.get("stops", []):
		var sp: Array = st.get("platform", [0.0, 0.0])
		stops.append({"s": float(st["s"]), "a": float(sp[0]), "b": float(sp[1]), "name": String(st.get("name", "")), "side": int(st.get("side", 1))})
	if stops.is_empty():                  # ältere Datei mit nur einem Halt
		stops.append({"s": stop_s, "a": platform.x, "b": platform.y, "name": "", "side": 1})
	stops.sort_custom(func(x, y): return float(x["s"]) < float(y["s"]))
	for i in stops.size():
		if absf(float(stops[i]["s"]) - stop_s) < absf(float(stops[main_stop]["s"]) - stop_s):
			main_stop = i
	speed_step = float(t.get("speed_step", 2.0))
	for p in t["points"]:
		points.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	for v in t["s"]:
		s_at.append(float(v))
	for v in t["vlim"]:
		vlim.append(float(v))
	# Vor jeder langsameren Stelle schon bremsen: von hinten nach vorn v_i = min(Grenze, sqrt(v_(i+1)^2 + 2 b ds))
	cap = vlim.duplicate()
	for i in range(cap.size() - 2, -1, -1):
		cap[i] = minf(cap[i], sqrt(cap[i + 1] * cap[i + 1] + 2.0 * plan_brake * speed_step))
	_build_samples()


## Nachschlagen statt halbieren (Auftrag 56, Leistung): je Meter das Segment, in dem dieser Meter beginnt.
func _build_seg_index() -> void:
	var last := s_at.size() - 2
	if last < 0:
		return
	var i := 0
	_seg_from = s_at[0]
	for m in int(s_at[last + 1] - s_at[0]) + 2:
		while i < last and s_at[i + 1] <= _seg_from + m:
			i += 1
		_seg_at.append(i)


func _build_samples() -> void:
	_build_seg_index()
	var n := int(length / SAMPLE) + 1
	for i in n:
		var p := pos_at(minf(i * SAMPLE, length))
		_samples.append(p)
		var key := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
		if not _grid.has(key):
			_grid[key] = []
		(_grid[key] as Array).append(i)


## Nummer des nächsten Halts, dessen Haltepunkt noch vor der Zugspitze `s` liegt (`stops.size()`, wenn keiner mehr kommt).
func next_stop_after(s: float, tolerance := 0.8) -> int:
	for i in stops.size():
		if float(stops[i]["s"]) >= s - tolerance:
			return i
	return stops.size()


## Index i mit s_at[i] <= s < s_at[i+1] (begrenzt auf die Segmente).
func _seg(s: float) -> int:
	var hi := s_at.size() - 2
	if s <= s_at[0]:
		return 0
	if s >= s_at[hi + 1]:
		return hi
	var i := _seg_at[int(s - _seg_from)]
	while i < hi and s_at[i + 1] <= s:
		i += 1
	return i


## Ort auf der Mittellinie bei Strecke s (außerhalb gerade verlängert).
func pos_at(s: float) -> Vector3:
	var i := _seg(s)
	var a := points[i]
	var b := points[i + 1]
	var seg := s_at[i + 1] - s_at[i]
	var t := (s - s_at[i]) / seg if seg > 0.0001 else 0.0
	return a.lerp(b, t)


## Fahrtrichtung (Einheitsvektor in der Ebene) bei Strecke s.
func dir_at(s: float) -> Vector3:
	var i := _seg(s)
	var d := points[i + 1] - points[i]
	d.y = 0.0
	return d.normalized()


## Tempo-Grenze bei Strecke s.
func limit_at(s: float) -> float:
	if vlim.is_empty():
		return 12.0
	var x := clampf(s / speed_step, 0.0, vlim.size() - 1.0001)
	var i := int(x)
	return lerpf(vlim[i], vlim[mini(i + 1, vlim.size() - 1)], x - i)


## Höchsttempo bei Strecke s unter Beachtung der Kurven weiter vorn (bremst rechtzeitig).
func cap_at(s: float) -> float:
	if cap.is_empty():
		return 12.0
	var x := clampf(s / speed_step, 0.0, cap.size() - 1.0001)
	var i := int(x)
	return lerpf(cap[i], cap[mini(i + 1, cap.size() - 1)], x - i)


## Nächster Punkt der Linie zu `p` (Ebene): Vector3(s, Abstand, Seite), Seite > 0 rechts der Fahrtrichtung (Abstand mit Vorzeichen).
## Weiter als `max_dist` entfernt: Abstand INF. Genauigkeit: Stützpunkte alle SAMPLE Meter, dann auf dem Segment verfeinert.
func project(p: Vector3, max_dist := 60.0) -> Vector3:
	var best := INF
	var best_i := -1
	var cx := floori(p.x / 8.0)
	var cz := floori(p.z / 8.0)
	for ring in range(1, int(max_dist / 8.0) + 2):
		for dx in range(-ring, ring + 1):
			for dz in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring and ring > 1:
					continue
				var key := Vector2i(cx + dx, cz + dz)
				if not _grid.has(key):
					continue
				for idx in _grid[key]:
					var sp: Vector3 = _samples[idx]
					var d := (sp.x - p.x) * (sp.x - p.x) + (sp.z - p.z) * (sp.z - p.z)
					if d < best:
						best = d
						best_i = idx
		# Alle Zellen bis zum Ring `ring` sind durchsucht: sicher bis ring * 8 m Entfernung
		if best_i >= 0 and sqrt(best) <= ring * 8.0:
			break
	if best_i < 0 or best > max_dist * max_dist:
		return Vector3(0.0, INF, 0.0)
	# Verfeinern: Strecke zwischen den Nachbarn des besten Stützpunkts
	var s0 := maxf(0.0, (best_i - 1) * SAMPLE)
	var s1 := minf(length, (best_i + 1) * SAMPLE)
	var a := pos_at(s0)
	var b := pos_at(s1)
	var ab := b - a
	ab.y = 0.0
	var ll := ab.length_squared()
	var t := 0.0
	if ll > 0.0001:
		t = clampf(((p.x - a.x) * ab.x + (p.z - a.z) * ab.z) / ll, 0.0, 1.0)
	var q := a + (b - a) * t
	var dist := Vector2(p.x - q.x, p.z - q.z).length()
	var s := lerpf(s0, s1, t)
	var dir := dir_at(s)
	# Seite: Fahrt nach -z, rechts ist +x; das Kreuzprodukt ist dann positiv
	var side := dist
	var cross := dir.x * (p.z - q.z) - dir.z * (p.x - q.x)
	if cross < 0.0:
		side = -dist
	return Vector3(s, dist, side)
