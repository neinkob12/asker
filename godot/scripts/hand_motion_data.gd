class_name HandMotionData
extends RefCounted
## Gewicht und Haltungen je Waffe für die neue Bewegung der Ego-Hände (`HandMotion`, Auftrag 59). Orte im Kamerabild (m), Winkel in Grad
## (Nicken, Gieren, Rollen).
##
##   lag, lag_max    Grad Nachlauf je rad/s Drehung und Grenze; `freq` Tempo der Feder (kleiner = schwerer); `step` Ausschlag je Schritt
##   kick_p, kick_r  Stoß je Schuss (m/s, Grad/s), `kick_side` Streuung (Gieren, Rollen), `kick_freq`/`kick_zeta` Feder dazu
##   after_*         der träge zweite Stoß in den Arm; `cam` Anteil des Kamerastoßes; `cycle` Verschluss: Halt hinten, Weg nach vorn (s)
##   run             Haltung beim Rennen; `pump` Ausschlag je Schritt darin; `holster`, `mid` Weg beim Ziehen
##   reload          Haltungen beim Nachladen über die Ladezeit (Schrot: eine feste Haltung, solange geladen wird)
##   mag             Zeiten des Magazinwechsels (Anteile, fehlt = Konstanten in `HandMotion`), `mag_axis` Richtung aus dem Schacht
const LONG_HOLSTER := {"p": Vector3(0.34, -0.62, -0.2), "a": Vector3(-58, 26, 22)}
const MELEE_HOLSTER := {"p": Vector3(0.36, -0.82, -0.3), "d": Vector3(-0.3, 0.5, -0.8), "e": Vector3(0.0, -0.8, -0.5)}
const MELEE_MID := {"p": Vector3(0.35, -0.5, -0.4), "d": Vector3(0.0, 0.8, -0.6), "e": Vector3(0.0, -0.6, -0.8)}
const WEAPONS := {
	"pistol": {
		"lag": 2.3, "lag_max": 7.0, "freq": 12.0, "step": 1.0,
		"cam": 1.3, "kick_p": Vector3(0.0, 0.5, 3.1), "kick_r": Vector3(560, 0, 0), "kick_side": Vector2(90, 170), "kick_freq": 25.0, "kick_zeta": 0.5,
		"after_p": Vector3(0.0, 0.1, 0.16), "after_r": Vector3(38, 0, 0), "after_freq": 9.0,
		"run": {"p": Vector3(0.21, -0.255, -0.4), "a": Vector3(-24, 30, 16)}, "pump": Vector3(0.012, 0.022, 0.045),
		"holster": {"p": Vector3(0.32, -0.62, -0.2), "a": Vector3(-72, -8, 6)}, "mid": {"p": Vector3(0.27, -0.33, -0.33), "a": Vector3(-34, 6, 20)},
		"reload": [
			{"t": 0.0, "p": Vector3(0.15, -0.17, -0.44), "a": Vector3(8, 10, 0)},
			{"t": 0.12, "p": Vector3(0.12, -0.105, -0.43), "a": Vector3(24, 24, -26)},
			{"t": 0.3, "p": Vector3(0.11, -0.09, -0.44), "a": Vector3(20, 28, -30)},
			{"t": 0.5, "p": Vector3(0.105, -0.08, -0.44), "a": Vector3(21, 26, -26)},
			{"t": 0.64, "p": Vector3(0.12, -0.2, -0.47), "a": Vector3(9, 38, -8)},
			{"t": 0.75, "p": Vector3(0.12, -0.195, -0.47), "a": Vector3(10, 36, -6)},
			{"t": 1.0, "p": Vector3(0.15, -0.17, -0.45), "a": Vector3(3, 8, 8)}],
	},
	# schwer und beidhändig: springt hoch, kommt langsam zurück
	"revolver": {
		"lag": 2.7, "lag_max": 7.5, "freq": 10.5, "step": 1.1, "cam": 2.6,
		"kick_p": Vector3(0.0, 0.85, 4.1), "kick_r": Vector3(860, 0, 0), "kick_side": Vector2(110, 210), "kick_freq": 19.0, "kick_zeta": 0.46,
		"after_p": Vector3(0.0, 0.2, 0.3), "after_r": Vector3(85, 0, 0), "after_freq": 7.5,
		"run": {"p": Vector3(0.12, -0.29, -0.4), "a": Vector3(-26, 24, 10)}, "pump": Vector3(0.012, 0.02, 0.03),
		"holster": {"p": Vector3(0.32, -0.62, -0.2), "a": Vector3(-72, -8, 6)}, "mid": {"p": Vector3(0.24, -0.34, -0.33), "a": Vector3(-34, 6, 16)},
		"reload": [
			{"t": 0.0, "p": Vector3(0.11, -0.19, -0.44), "a": Vector3(6, 8, 0)},
			{"t": 0.1, "p": Vector3(0.12, -0.15, -0.43), "a": Vector3(16, 20, 14)},
			{"t": 0.22, "p": Vector3(0.13, -0.17, -0.42), "a": Vector3(56, 16, 10)},
			{"t": 0.3, "p": Vector3(0.13, -0.16, -0.42), "a": Vector3(50, 18, 10)},
			{"t": 0.42, "p": Vector3(0.13, -0.13, -0.45), "a": Vector3(-16, 24, 18)},
			{"t": 0.62, "p": Vector3(0.125, -0.135, -0.45), "a": Vector3(-12, 24, 18)},
			{"t": 0.75, "p": Vector3(0.12, -0.16, -0.44), "a": Vector3(8, 16, 12)},
			{"t": 1.0, "p": Vector3(0.11, -0.19, -0.44), "a": Vector3(3, 6, 2)}],
	},
	# leicht je Schuss, im Dauerfeuer drückt es stetig nach hinten und oben
	"smg": {
		"lag": 2.6, "lag_max": 7.0, "freq": 10.0, "step": 1.1, "cam": 0.85, "cycle": Vector2(0.026, 0.034),
		"kick_p": Vector3(0.0, 0.32, 2.3), "kick_r": Vector3(250, 0, 0), "kick_side": Vector2(130, 190), "kick_freq": 27.0, "kick_zeta": 0.5,
		"after_p": Vector3(0.0, 0.055, 0.17), "after_r": Vector3(17, -5, 6), "after_freq": 7.0,
		"run": {"p": Vector3(0.2, -0.28, -0.36), "a": Vector3(2, 50, -4)}, "pump": Vector3(0.012, 0.018, 0.024),
		"holster": LONG_HOLSTER, "mid": {"p": Vector3(0.26, -0.36, -0.33), "a": Vector3(-30, 28, 16)},
		"mag": {"drop": 0.1, "seen": 0.15, "near": 0.35, "in": 0.44, "on": 0.6, "back": 0.68, "go": 0.705, "away": 0.9}, "mag_axis": Vector3(0.0, -0.9945, 0.105),
		"reload": [
			{"t": 0.0, "p": Vector3(0.15, -0.21, -0.42), "a": Vector3(6, 10, 0)},
			{"t": 0.1, "p": Vector3(0.14, -0.15, -0.4), "a": Vector3(22, 24, -24)},
			{"t": 0.28, "p": Vector3(0.13, -0.135, -0.41), "a": Vector3(19, 28, -28)},
			{"t": 0.44, "p": Vector3(0.125, -0.125, -0.41), "a": Vector3(20, 26, -24)},
			{"t": 0.59, "p": Vector3(0.13, -0.22, -0.42), "a": Vector3(8, 26, 14)},
			{"t": 0.71, "p": Vector3(0.13, -0.215, -0.42), "a": Vector3(9, 25, 12)},
			{"t": 1.0, "p": Vector3(0.155, -0.215, -0.42), "a": Vector3(3, 8, 6)}],
	},
	# lang und schwer: Der Stoß geht in die Schulter, die Mündung steigt träge
	"shotgun": {
		"lag": 3.1, "lag_max": 8.0, "freq": 8.0, "step": 1.25, "cam": 3.4,
		"kick_p": Vector3(0.0, 0.65, 4.9), "kick_r": Vector3(560, 0, 0), "kick_side": Vector2(80, 160), "kick_freq": 17.0, "kick_zeta": 0.52,
		"after_p": Vector3(0.0, 0.16, 0.42), "after_r": Vector3(95, 0, 0), "after_freq": 6.5,
		"run": {"p": Vector3(0.21, -0.29, -0.35), "a": Vector3(6, 52, -6)}, "pump": Vector3(0.012, 0.016, 0.022),
		"holster": LONG_HOLSTER, "mid": {"p": Vector3(0.26, -0.37, -0.33), "a": Vector3(-26, 30, 16)},
		"reload": [{"t": 0.0, "p": Vector3(0.17, -0.2, -0.4), "a": Vector3(16, 26, -34)}, {"t": 1.0, "p": Vector3(0.17, -0.2, -0.4), "a": Vector3(16, 26, -34)}],
	},
	# Nahkampf: nur Haltung, Gewicht und Weg beim Ziehen, die Hiebe stehen in `HandSwing`
	"bat": {"lag": 3.0, "lag_max": 9.0, "freq": 8.5, "step": 1.25, "kick_p": Vector3.ZERO, "kick_r": Vector3.ZERO, "kick_side": Vector2.ZERO, "kick_freq": 18.0, "kick_zeta": 0.5,
		"after_p": Vector3.ZERO, "after_r": Vector3.ZERO, "after_freq": 8.0, "pump": Vector3(0.014, 0.02, 0.03),
		"run": {"p": Vector3(0.31, -0.39, -0.4), "d": Vector3(0.2, 0.8, 0.56), "e": Vector3(0.09, 0.56, -0.82)}, "holster": MELEE_HOLSTER, "mid": MELEE_MID},
	"knife": {"lag": 1.8, "lag_max": 6.0, "freq": 14.0, "step": 0.9, "kick_p": Vector3.ZERO, "kick_r": Vector3.ZERO, "kick_side": Vector2.ZERO, "kick_freq": 18.0, "kick_zeta": 0.5,
		"after_p": Vector3.ZERO, "after_r": Vector3.ZERO, "after_freq": 8.0, "pump": Vector3(0.014, 0.02, 0.03),
		"run": {"p": Vector3(0.25, -0.38, -0.42), "d": Vector3(-0.35, 0.55, -0.76), "e": Vector3(0.0, -0.8, -0.6)}, "holster": MELEE_HOLSTER, "mid": MELEE_MID},
	"crowbar": {"lag": 2.7, "lag_max": 8.5, "freq": 9.5, "step": 1.15, "kick_p": Vector3.ZERO, "kick_r": Vector3.ZERO, "kick_side": Vector2.ZERO, "kick_freq": 18.0, "kick_zeta": 0.5,
		"after_p": Vector3.ZERO, "after_r": Vector3.ZERO, "after_freq": 8.0, "pump": Vector3(0.014, 0.02, 0.03),
		"run": {"p": Vector3(0.29, -0.37, -0.42), "d": Vector3(0.05, 0.9, 0.42), "e": Vector3(0.0, 0.42, -0.9)}, "holster": MELEE_HOLSTER, "mid": MELEE_MID},
	"plank": {"lag": 3.2, "lag_max": 9.5, "freq": 7.8, "step": 1.3, "kick_p": Vector3.ZERO, "kick_r": Vector3.ZERO, "kick_side": Vector2.ZERO, "kick_freq": 18.0, "kick_zeta": 0.5,
		"after_p": Vector3.ZERO, "after_r": Vector3.ZERO, "after_freq": 8.0, "pump": Vector3(0.014, 0.02, 0.03),
		"run": {"p": Vector3(0.31, -0.39, -0.4), "d": Vector3(0.2, 0.8, 0.56), "e": Vector3(0.09, 0.56, -0.82)}, "holster": MELEE_HOLSTER, "mid": MELEE_MID},
	"broken_bottle": {"lag": 1.9, "lag_max": 6.0, "freq": 13.5, "step": 0.9, "kick_p": Vector3.ZERO, "kick_r": Vector3.ZERO, "kick_side": Vector2.ZERO, "kick_freq": 18.0, "kick_zeta": 0.5,
		"after_p": Vector3.ZERO, "after_r": Vector3.ZERO, "after_freq": 8.0, "pump": Vector3(0.014, 0.02, 0.03),
		"run": {"p": Vector3(0.25, -0.38, -0.42), "d": Vector3(-0.35, 0.55, -0.76), "e": Vector3(0.0, -0.8, -0.6)}, "holster": MELEE_HOLSTER, "mid": MELEE_MID},
}
