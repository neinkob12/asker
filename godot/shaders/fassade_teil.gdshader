// Bauteile der neuen Fassaden (Auftrag 61, docs/haeuser.md). COLOR.rgb = Farbe, COLOR.a: 1 = Schmuckfarbe des Hauses (INSTANCE_CUSTOM.rgb),
// 0,5 = Glas, 0 = eigene Farbe. Ein Material für alle Teile; `leiste` = Gesimse und Leisten in den Haus-Kacheln (keine Exemplare).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

uniform float night = 0.0;
uniform float lit_share = 0.55;
uniform float wet = 0.0;
uniform float leiste = 0.0;

varying vec3 v_w;
varying vec3 v_tint;
varying float v_rnd;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_tint = leiste > 0.5 ? vec3(1.0) : mix(vec3(1.0), INSTANCE_CUSTOM.rgb, step(0.75, COLOR.a));
	v_rnd = leiste > 0.5 ? 0.5 : INSTANCE_CUSTOM.a;
}

void fragment() {
	// Normale je Dreieck, am Blickvektor ausgerichtet (klare Kanten, siehe flat.gdshader)
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 c = COLOR.rgb * v_tint;
	float rough = 0.85;
	float glas = step(0.25, COLOR.a) * step(COLOR.a, 0.75) * (1.0 - leiste);
	if (glas > 0.5) {
		vec3 V = normalize(CAMERA_POSITION_WORLD - v_w);
		vec3 r = reflect(-V, nw);
		EMISSION = stadt_spiegel(r) * schlick(0.1, dot(nw, V)) * probe_maske()
				+ vec3(1.0, 0.66, 0.34) * 0.26 * step(v_rnd, lit_share * 0.8) * smoothstep(0.3, 0.7, night);
		rough = 0.12;
	} else {
		// Staub oben auf Gesimsen, dunkler auf der Unterseite; grobe Töne statt feinem Korn
		float n = vnoise(vec2(v_w.x + v_w.z, v_w.y) * 1.7);
		c *= 0.93 + 0.1 * n;
		c *= mix(1.0, 0.86, smoothstep(0.5, 0.95, nw.y));
		c *= mix(1.0, 0.8, smoothstep(0.5, 0.95, -nw.y));
		c *= mix(1.0, 0.7, leiste * exp(-max(v_w.y, 0.0) * 4.0) * (0.6 + 0.6 * n));       // Spritzwasser am Sockel
		c *= 1.0 - wet * 0.16;
		rough = mix(rough, 0.45, wet * 0.5);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
