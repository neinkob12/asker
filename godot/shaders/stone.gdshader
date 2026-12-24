// Tuffstein-Mauerwerk für die Severinstorburg: Quader in Reihen, Fugen, Verwitterung (Weltkoordinaten, je Seite projiziert).
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "platz.gdshaderinc"
#include "platz/strasse_mat.gdshaderinc"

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
	float probe = probe_maske();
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
	float neu = probe * platz_maske(v_world);
	if (neu > 0.002) {
		// Vorzeige-Platz (Auftrag 68): gebrochene Quader mit Tiefe, Lagen aus hellem Tuff, dunklem Basalt und ausgebesserten Stellen
		vec3 seite = abs(v_nrm.y) > 0.7 ? vec3(1.0, 0.0, 0.0) : (abs(v_nrm.x) > abs(v_nrm.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
		vec3 hoch = abs(v_nrm.y) > 0.7 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
		vec3 blick = normalize(v_world - CAMERA_POSITION_WORLD);
		const float KACHEL = 2.7;
		vec2 uv = vec2(p.x, -p.y) / KACHEL;
		// jede zweite Kachel versetzt, sonst sieht man das Muster an der hohen Wand
		uv.x += floor(uv.y) * 0.37;
		vec2 dx = dFdx(vec2(p.x, -p.y) / KACHEL);
		vec2 dy = dFdy(vec2(p.x, -p.y) / KACHEL);
		float px = max(length(dx), length(dy)) * KACHEL;
		if (probe_guete > 1 && px < 0.02) {
			vec3 v = vec3(dot(blick, seite), -dot(blick, hoch), max(-dot(blick, v_nrm), 0.05));
			uv = platz_tiefe(uv, P_MAUER, v, 0.055 / KACHEL * (1.0 - smoothstep(0.012, 0.02, px)), 18, dx, dy);
		}
		vec4 c = platz_farbe(uv, P_MAUER, dx, dy);
		vec4 s = platz_flaeche(uv, P_MAUER, dx, dy);
		float gross = vnoise(p * 0.19 + 4.0) * 0.55 + vnoise(p * 0.7) * 0.3 + vnoise(p * 2.9) * 0.15;
		vec3 tuff = mix(vec3(0.3, 0.265, 0.21), vec3(0.44, 0.4, 0.33), smoothstep(0.3, 0.7, gross));
		float basalt = smoothstep(0.62, 0.7, vnoise(vec2(p.x * 0.45, floor(p.y / 0.45) * 1.7) + 17.0));
		tuff = mix(tuff, vec3(0.17, 0.168, 0.165), basalt * 0.7);
		vec3 a3 = tuff * c.rgb * mix(0.5, 1.0, s.w);
		// Regenläufe schwarz, Ruß unter Vorsprüngen, unten Spritzwasser und Moos, oben Kalk
		float lauf = vnoise(vec2(p.x * 3.1, p.y * 0.2)) * vnoise(vec2(p.x * 0.8 + 9.0, p.y * 0.09));
		a3 *= 1.0 - 0.5 * smoothstep(0.22, 0.6, lauf);
		float fuss = exp(-max(v_world.y - 0.14, 0.0) * 1.3);
		a3 = mix(a3, a3 * vec3(0.5, 0.56, 0.38), clamp(fuss * (0.35 + vnoise(p * 1.7)), 0.0, 1.0));
		a3 = mix(a3, vec3(0.42, 0.41, 0.38), 0.25 * smoothstep(0.66, 0.8, vnoise(p * 1.3 + 40.0)));
		albedo = mix(albedo, a3, neu);
		rough = mix(rough, clamp(s.z, 0.7, 1.0), neu);
		if (probe_guete > 0) {
			vec3 n3 = normalize(v_nrm + seite * s.x * 1.2 + hoch * s.y * 1.2);
			NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(n3, 0.0)).xyz), neu));
		}
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
}
