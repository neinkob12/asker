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
	}


static func text() -> String:
	var m := snapshot()
	var warn := ""
	if m["draw_calls"] > BUDGET_DRAW_CALLS or m["triangles"] > BUDGET_TRIANGLES:
		warn = "  (über Budget)"
	return "%d FPS  ·  %.1f ms\nDraw Calls %d  ·  Dreiecke %.2f Mio%s\nObjekte %d  ·  Knoten %d  ·  VRAM %d MB\n%s" % [
		m["fps"], m["frame_ms"], m["draw_calls"], m["triangles"] / 1.0e6, warn, m["objects"], m["nodes"], m["video_mb"], PhysBudget.text()]
