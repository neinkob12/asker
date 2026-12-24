// Stoff im Wind (Auftrag 67, scripts/details/cloth.gd): Fahnen und Decken am Fenster. Je Instanz: rgb = Farbe, a = Nummer des Musters.
//   UV.x läuft vom festen Rand (0) zum freien (1), COLOR.r sagt, wie weit sich der Punkt bewegen darf (0 = Stange, Naht).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

#include "common.gdshaderinc"

uniform float wind = 0.2;
uniform float decke = 0.0;                       // 1: hängt über dem Fensterbrett statt an der Stange

varying vec3 v_farbe;
varying float v_art;
varying float v_falte;

void vertex() {
	v_farbe = INSTANCE_CUSTOM.rgb;
	v_art = INSTANCE_CUSTOM.a;
	vec3 ort = MODEL_MATRIX[3].xyz;
	float z = hash21(ort.xz) * 6.28;
	float t = TIME * (1.4 + 2.4 * wind) + z;
	float boe = 0.65 + 0.35 * sin(TIME * 0.7 + z * 3.0) * sin(TIME * 0.31 + z);
	float frei = COLOR.r;
	if (decke < 0.5) {
		float s = UV.x;
		// ohne Wind hängt das freie Ende herunter, mit Wind steht es waagrecht und schlägt Wellen
		float steht = clamp(wind * boe * 1.7, 0.08, 1.0);
		float w = sin(s * 6.5 - t * 3.0 + UV.y * 1.2) * 0.13 * s * (0.35 + steht);
		v_falte = cos(s * 6.5 - t * 3.0 + UV.y * 1.2) * s * (0.35 + steht);
		VERTEX.z += w * frei * (0.4 + steht);
		VERTEX.x *= mix(0.62, 1.0, steht);
		VERTEX.y -= s * s * 0.55 * (1.0 - steht) * frei;
		VERTEX.x += sin(s * 9.0 - t * 4.1) * 0.03 * s * frei;
	} else {
		v_falte = sin(UV.x * 21.0 + z) * 0.3 * frei;
		VERTEX.z += (0.012 * sin(UV.x * 21.0 + z) + 0.06 * max(sin(t * 0.9 + UV.x * 2.0), 0.0) * wind * 2.0) * frei;
	}
}

void fragment() {
	vec3 c = v_farbe;
	float a = floor(v_art + 0.5);
	if (a == 1.0) {                                       // zwei Streifen
		c = mix(vec3(0.80, 0.79, 0.76), c, step(0.5, UV.y));
	} else if (a == 2.0) {                                // Regenbogen
		float k = floor(UV.y * 6.0);
		c = k < 1.0 ? vec3(0.42, 0.10, 0.45) : (k < 2.0 ? vec3(0.06, 0.18, 0.58) : (k < 3.0 ? vec3(0.03, 0.38, 0.14) : (k < 4.0 ? vec3(0.86, 0.68, 0.05) : (k < 5.0 ? vec3(0.82, 0.30, 0.03) : vec3(0.70, 0.04, 0.05)))));
	} else if (a == 3.0) {                                // Karo
		vec2 q = floor(UV * vec2(9.0, 7.0));
		c = mix(c, vec3(0.78, 0.76, 0.72), 0.75 * mod(q.x + q.y, 2.0));
	} else if (a == 4.0) {                                // Punkte
		c = mix(c, vec3(0.80, 0.78, 0.74), 1.0 - smoothstep(0.20, 0.24, length(fract(UV * vec2(8.0, 6.0)) - 0.5)));
	}
	float naht = step(0.965, abs(UV.y - 0.5) * 2.0);
	ALBEDO = c * (1.0 - 0.12 * naht) * (0.86 + 0.16 * clamp(v_falte, -1.0, 1.0));
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	BACKLIGHT = c * 0.35;
}
