class_name PerfMonitor
extends RefCounted
## Messwerte für F3 und tools/measure.gd: Bilder pro Sekunde, Draw Calls, Dreiecke, Objekte.
## Ziele (Stufe 6): unter 2000 Draw Calls und 3 Mio. Dreiecke in Sicht.

const BUDGET_DRAW_CALLS := 2000
const BUDGET_TRIANGLES := 3000000


static func snapshot() -> Dictionary:
	return {
		"fps": Engine.get_frames_per_second(),
		"frame_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"video_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"phys_active": int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		"phys_pairs": int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)),
	}


static func text() -> String:
	var m := snapshot()
	var warn := ""
	if m["draw_calls"] > BUDGET_DRAW_CALLS or m["triangles"] > BUDGET_TRIANGLES:
		warn = "  (über Budget)"
	return "%d FPS  ·  %.1f ms  ·  längstes Bild %.0f ms\n%s\nDraw Calls %d  ·  Dreiecke %.2f Mio%s\nObjekte %d  ·  Knoten %d  ·  VRAM %d MB\n%s\n%s" % [
		m["fps"], 1000.0 / maxf(m["fps"], 1.0), GraphicsLevel.worst_ms(), graphics_text(), m["draw_calls"], m["triangles"] / 1.0e6, warn, m["objects"], m["nodes"], m["video_mb"], figures_text(), stream_text(m) + actors_text() + "\n" + PhysBudget.text()]


## Grafikkarte und Grafikstufe (Auftrag 56, Leistung); bei „automatisch“ auch, was die Karte je Bild braucht.
static func graphics_text() -> String:
	var g := GraphicsLevel.current
	var card := RenderingServer.get_video_adapter_name()
	if g == null:
		return card if card != "" else "ohne Bild"
	return "%s  ·  Grafik %s%s" % [card if card != "" else "ohne Bild", g.label(), "  ·  Karte %.1f ms" % g.gpu_ms if g.gpu_ms > 0.0 else ""]


## Wie viele Figuren leben und wie weit das von der Obergrenze `MAX_FIGURES` entfernt ist (die Grenze erzwingt nur die Galerie im
## Testmenü; im Spiel zeigt diese Zeile, ob der Wert je erreicht wird).
static func figures_text() -> String:
	var n: int = PersonModel.live_count
	var cap: int = PersonModel.cap()
	return "Figuren %d/%d%s" % [n, cap, "  (Grenze erreicht)" if n >= cap else ""]


## Zeile für das Laden nach Bedarf (Auftrag 55): Zellen, Kollisionsformen, Lichter, Physik. Ohne Streamer nur die Physik.
static func stream_text(m: Dictionary = {}) -> String:
	if m.is_empty():
		m = snapshot()
	var st: Dictionary = StreamCells.stats
	var phys := "Physik %.1f ms  ·  %d aktiv  ·  %d Paare" % [m["physics_ms"], m["phys_active"], m["phys_pairs"]]
	if int(st.get("cells", 0)) == 0:
		return phys
	var mode := "" if bool(st.get("enabled", false)) else "  (Streaming aus)"
	return "Zellen %d/%d  ·  Formen %d/%d  ·  Lichter %d/%d%s\n%s" % [st["vis_on"], st["cells"], st["shapes_on"], st["shapes"],
			st["lamps_on"], st["lamps"], mode, phys]


## Zeile für die Akteure (Auftrag 55, Teil B): gebaute Figuren und Pool, Stufen nah/mittel/fern, Fahrzeugkörper. Leer, wenn es keine gibt.
static func actors_text() -> String:
	var a: Dictionary = ActorLod.stats
	if int(a.get("live", 0)) + int(a.get("pooled", 0)) == 0:
		return ""
	var tree := Engine.get_main_loop() as SceneTree
	var bodies := tree.get_nodes_in_group("traffic_vehicles").size() if tree != null else 0
	return "\nFiguren %d gebaut · %d Pool · Stufen %d/%d/%d · Fahrzeugkörper %d" % [a["live"], a["pooled"], a["tier0"], a["tier1"], a["tier2"], bodies]
