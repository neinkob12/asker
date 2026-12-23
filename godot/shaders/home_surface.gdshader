// Flächen der eigenen Wohnung und der Hofmauer in lokalen Metern des Netzes (das Haus steht schräg zu den Weltachsen, die Muster aus
// room_surface.gdshader liefen sonst schräg durch die Räume). Ein Netz für alles: UV.x trägt das Muster, COLOR die Hauptfarbe,
// UV2 = (zweite Helligkeit, Maß). Muster: 0 Putz, 1 Schachbrett, 2 Laminat, 3 Wandfliesen bis zur Höhe UV2.y, darüber Putz,
// 4 Steinboden im Treppenhaus, 5 Wand mit Ölsockel bis UV2.y, 6 Hofpflaster, 7 Beton,
// 8 Terrazzo.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"

uniform float wetness = 0.0;

varying vec3 v_pos;
varying vec3 v_n;

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	v_pos = VERTEX;
	v_n = NORMAL;
}

void fragment() {
	vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(fn, VIEW) < 0.0 ? -fn : fn;
	int pattern = int(UV.x + 0.5);
	bool flat_ = abs(v_n.y) > 0.7;
	vec2 p = flat_ ? v_pos.xz : vec2(abs(v_n.x) > abs(v_n.z) ? v_pos.z : v_pos.x, v_pos.y);
	float px = max(length(dFdx(p)), length(dFdy(p)));
	float fine = 1.0 - smoothstep(0.006, 0.04, px);
	vec3 col = lin(COLOR.rgb);
	float rough = 0.9;
	float n = vnoise(p * 1.7 + 5.0);
	col *= 0.95 + 0.08 * n;

	if (pattern == 1 && flat_) {
		// Schachbrett, 24 cm, übereck verlegt, abgetreten
		vec2 g = vec2(p.x + p.y, p.y - p.x) * 0.70711 / 0.24;
		vec2 cell = floor(g);
		vec2 e = min(fract(g), 1.0 - fract(g)) * 0.24;
		float chk = mod(cell.x + cell.y, 2.0);
		vec3 dark = vec3(0.014, 0.014, 0.017);
		vec3 light = vec3(0.68, 0.66, 0.6);
		col = mix(light, dark, chk) * (0.86 + 0.2 * hash21(cell + 2.0));
		col = mix(col, vec3(0.16, 0.15, 0.13), (1.0 - smoothstep(0.002, 0.002 + max(px, 0.003), min(e.x, e.y))) * fine);
		col = mix(col, vec3(0.2, 0.18, 0.15), 0.18 * smoothstep(0.55, 0.9, vnoise(p * 4.0)));
		rough = 0.42;
	} else if (pattern == 2 && flat_) {
		float row = floor(p.y / 0.17);
		float ax = p.x + hash11(row * 1.7) * 1.25;
		float plank = hash21(vec2(floor(ax / 1.25), row));
		float grain = mix(0.5, vnoise(vec2(ax * 2.0, p.y * 40.0 + plank * 9.0)), fine);
		col *= (0.78 + 0.3 * plank) * (0.88 + 0.24 * grain);
		vec2 e = vec2(min(fract(ax / 1.25), 1.0 - fract(ax / 1.25)) * 1.25, min(fract(p.y / 0.17), 1.0 - fract(p.y / 0.17)) * 0.17);
		col *= 1.0 - 0.6 * (1.0 - smoothstep(0.002, 0.002 + max(px, 0.003), min(e.x, e.y))) * fine;
		rough = 0.55;
	} else if (pattern == 3) {
		if (p.y < UV2.y || flat_) {
			vec2 g = p / 0.2;
			vec2 e = min(fract(g), 1.0 - fract(g)) * 0.2;
			col = lin(COLOR.rgb) * (0.94 + 0.07 * hash21(floor(g)));
			col = mix(col, vec3(0.26, 0.255, 0.24), (1.0 - smoothstep(0.002, 0.002 + max(px, 0.003), min(e.x, e.y))) * fine);
			rough = 0.25;
		}
	} else if (pattern == 4 && flat_) {
		vec2 g = p / 0.3;
		vec2 cell = floor(g);
		vec2 e = min(fract(g), 1.0 - fract(g)) * 0.3;
		float speck = step(0.78, hash21(floor(p * 90.0))) * fine;
		col *= 0.86 + 0.2 * hash21(cell) + 0.25 * speck;
		col *= 1.0 - 0.45 * (1.0 - smoothstep(0.003, 0.003 + max(px, 0.003), min(e.x, e.y))) * fine;
		rough = 0.5;
	} else if (pattern == 8) {
		// Terrazzo: kleine Steine in drei Tönen
		vec2 g = p * 85.0;
		vec2 c = floor(g);
		float r = hash21(c);
		float korn = 1.0 - smoothstep(0.25, 0.48, length(fract(g) - 0.5 + (vec2(hash21(c + 3.0), hash21(c + 7.0)) - 0.5) * 0.4));
		vec3 st = r < 0.4 ? vec3(0.62, 0.58, 0.5) : (r < 0.7 ? vec3(0.16, 0.14, 0.12) : vec3(0.36, 0.2, 0.14));
		col = mix(col * 0.8, mix(col * 0.8, st, 0.75), korn * step(0.25, hash21(c + 11.0)) * (1.0 - smoothstep(0.004, 0.012, px)));
		rough = 0.35;
	} else if (pattern == 5 && !flat_) {
		if (p.y < UV2.y) {
			col = lin(COLOR.rgb) * vec3(0.33, 0.4, 0.34) * (0.92 + 0.1 * n);
			rough = 0.4;
		}
		col = mix(col, vec3(0.05), (1.0 - smoothstep(0.012, 0.012 + max(px, 0.004), abs(p.y - UV2.y))) * 0.8);
	} else if (pattern == 6 && flat_) {
		vec2 q = vec2(p.x / 0.2, p.y / 0.1);
		q.x += 0.5 * mod(floor(q.y), 2.0);
		vec2 f = fract(q);
		vec2 e = min(f, 1.0 - f) * vec2(0.2, 0.1);
		float seen = 1.0 - smoothstep(0.012, 0.06, px);
		col *= mix(1.0, 0.84 + 0.3 * hash21(floor(q)), seen);
		float gap = (1.0 - smoothstep(0.003, 0.004 + max(px, 0.004), min(e.x, e.y))) * seen;
		float moss = smoothstep(0.5, 0.75, vnoise(p * 0.55 + 3.0));
		col = mix(col, mix(vec3(0.03, 0.03, 0.028), vec3(0.035, 0.06, 0.018), moss), gap);
		col *= 0.75 + 0.5 * vnoise(p * 0.35);
		rough = 0.9;
	} else if (pattern == 7) {
		col *= 0.85 + 0.25 * vnoise(p * vec2(3.0, 0.7)) ;
		col *= 1.0 - 0.3 * exp(-max(v_pos.y - 0.14, 0.0) * 2.5) * (flat_ ? 0.0 : 1.0);
	}
	if (!flat_ && pattern != 7 && pattern != 3) {
		col *= 0.8 + 0.2 * smoothstep(0.1, 0.55, v_pos.y);
	}
	if (pattern == 6 || pattern == 7) {
		col *= 1.0 - 0.35 * wetness;
		rough = mix(rough, 0.3, wetness * 0.7);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
