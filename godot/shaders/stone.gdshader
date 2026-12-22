// Tuffstein-Mauerwerk für die Severinstorburg: Quader in Reihen, Fugen, Verwitterung (Weltkoordinaten, je Seite projiziert).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

uniform vec3 stone_a : source_color = vec3(0.36, 0.33, 0.28);
uniform vec3 stone_b : source_color = vec3(0.5, 0.45, 0.38);
uniform float course : hint_range(0.1, 1.0) = 0.34;

varying vec3 v_world;
varying vec3 v_nrm;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p;
	if (abs(v_nrm.y) > 0.7) {
		p = v_world.xz;
	} else if (abs(v_nrm.x) > abs(v_nrm.z)) {
		p = vec2(v_world.z, v_world.y);
	} else {
		p = vec2(v_world.x, v_world.y);
	}
	float row = floor(p.y / course);
	float len = 0.55 + 0.35 * hash11(row);
	float q = p.x / len + hash11(row * 3.7) * 9.0;
	float cell = floor(q);
	vec2 f = vec2(fract(q) * len, fract(p.y / course) * course);
	float d = min(min(f.x, len - f.x), min(f.y, course - f.y));
	float tone = hash21(vec2(cell, row));
	vec3 base = mix(stone_a, stone_b, tone) * (0.8 + 0.35 * vnoise(p * 7.0));
	vec3 albedo = mix(vec3(0.07, 0.065, 0.06), base, smoothstep(0.012, 0.03, d));
	albedo *= 1.0 - 0.35 * exp(-max(v_world.y - 0.14, 0.0) * 0.7) * vnoise(p * 2.0);
	float rough = 0.95;
	float probe = probe_maske(v_world.xz);
	if (probe > 0.002) {
		// Tuff und Trachyt der Torburg: Quader aus der Karte, darüber große Verfärbungen, Ruß unter Vorsprüngen, Moos am Fuß
		vec2 uv = vec2(p.x, -p.y) / 2.6;
		vec3 c = mat_farbe(uv, M_QUADER);
		vec3 s = mat_flaeche(uv, M_QUADER);
		float gross = vnoise(p * 0.23 + 4.0) * 0.6 + vnoise(p * 0.9) * 0.4;
		vec3 a2 = mix(stone_a, stone_b, smoothstep(0.25, 0.75, gross)) * c * 1.05;
		float lauf = vnoise(vec2(p.x * 2.6, p.y * 0.22)) * vnoise(vec2(p.x * 0.7 + 9.0, p.y * 0.1));
		a2 *= 1.0 - 0.3 * smoothstep(0.25, 0.75, lauf);
		float fuss = exp(-max(v_world.y - 0.14, 0.0) * 1.1);
		a2 = mix(a2, a2 * vec3(0.62, 0.68, 0.5), clamp(fuss * (0.4 + vnoise(p * 1.7)), 0.0, 1.0));
		albedo = mix(albedo, a2, probe);
		rough = mix(rough, s.z, probe);
		if (probe_guete > 0) {
			NORMAL = mat_kippen(NORMAL, VERTEX, p, s.xy * 1.35 * probe);
		}
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
}
