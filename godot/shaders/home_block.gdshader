// Häuserblock um den Hof der eigenen Wohnung (data/home_block.bin, tools/build_home_block.py). Ein Material für alles:
// COLOR = Farbe (sRGB), UV = Meter in der Fläche (v nach oben), UV2 = (Art, Zusatz). Arten wie in build_home_block.py:
// 0 Putz, 1 Ziegel, 2 Fensterscheibe, 3 Lack und Metall (Zusatz = Glanz), 4 Rolltor, 5 Schiefer, 6 Markise, 7 Stein, 8 Drahtglas,
// 9 alter Ziegel, 10 Ware im Schaufenster, 11 Beton und Asphalt (Zusatz = Glätte)
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float lit_share : hint_range(0.0, 1.0) = 0.45;

varying flat int v_kind;
varying vec3 v_pos;
varying vec3 v_nw;

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	v_kind = int(UV2.x + 0.5);
	v_pos = VERTEX;
	v_nw = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float probe = probe_maske();
	vec2 p = UV;
	float px = max(max(length(dFdx(p)), length(dFdy(p))), 1e-5);
	float nah = 1.0 - smoothstep(0.004, 0.02, px);
	vec3 col = lin(COLOR.rgb);
	float rough = 0.88;
	float metal = 0.0;
	float spec = 0.3;
	vec3 emit = vec3(0.0);
	vec2 neig = vec2(0.0);
	bool boden = v_nw.y > 0.7;
	float gross = vnoise(p * 0.6 + 7.0);
	float hoch = v_pos.y - 0.14;
	if (v_kind == 0 || v_kind == 7) {
		vec3 c = mix(vec3(1.0), mat_farbe(vec2(p.x, -p.y) / 2.6, v_kind == 0 ? M_PUTZ : M_PUTZ_RAU), 0.45 * probe);
		vec3 s = mat_flaeche(vec2(p.x, -p.y) / 2.6, v_kind == 0 ? M_PUTZ : M_PUTZ_RAU);
		col *= c * (0.9 + 0.16 * gross);
		neig = s.xy * 0.6 * probe;
		float schmutz = exp(-max(hoch, 0.0) * 2.2) * (0.4 + 0.8 * vnoise(p * vec2(2.4, 3.2)));
		col *= mix(vec3(1.0), vec3(0.6, 0.55, 0.48), clamp(schmutz, 0.0, 1.0) * 0.7 * float(!boden));
		// Regenfahnen
		col *= 1.0 - 0.13 * smoothstep(0.55, 0.9, vnoise(vec2(p.x * 6.0, p.y * 0.35)));
	} else if (v_kind == 1 || v_kind == 9) {
		// Läuferverband 25 x 7,7 cm; Zusatz 1 = hochkant (Stürze)
		vec2 q = UV2.y > 0.5 ? vec2(p.x / 0.077, p.y / 0.25) : vec2(p.x / 0.25, p.y / 0.077);
		q.x += UV2.y > 0.5 ? 0.0 : 0.5 * mod(floor(q.y), 2.0);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		vec2 size = UV2.y > 0.5 ? vec2(0.077, 0.25) : vec2(0.25, 0.077);
		vec2 e = min(f, 1.0 - f) * size;
		float d = min(e.x, e.y);
		float r = hash21(cell);
		float weit = 1.0 - smoothstep(0.012, 0.045, px);
		vec3 stein = col * mix(vec3(0.7, 0.66, 0.64), vec3(1.28, 1.22, 1.15), r);
		stein = mix(stein, col * vec3(0.42, 0.38, 0.4), step(v_kind == 9 ? 0.86 : 0.93, hash21(cell + 9.0)));
		stein *= 0.88 + 0.24 * vnoise(p * 60.0);
		vec3 fuge = (v_kind == 9 ? vec3(0.17, 0.15, 0.125) : vec3(0.3, 0.27, 0.235)) * (0.85 + 0.3 * gross);
		float fg = (1.0 - smoothstep(0.004, 0.007 + px, d)) * mix(0.6, 1.0, nah);
		col = mix(mix(stein, fuge, fg), col * 0.86 + fuge * 0.1, 1.0 - weit);
		// Flecken aus helleren und dunkleren Steinen, auch von weitem
		col *= 0.78 + 0.44 * mix(vnoise(p * vec2(1.6, 4.0)), vnoise(p * vec2(5.0, 13.0) + 5.0), 0.5 * (1.0 - smoothstep(0.03, 0.1, px)) + 0.1);
		neig = (step(0.5, f) * 2.0 - 1.0) * (1.0 - smoothstep(0.003, 0.011, d)) * 0.45 * nah * vec2(1.0, 1.0);
		neig += (vec2(hash21(cell + 3.0), hash21(cell + 6.0)) - 0.5) * 0.1 * nah;
		float alt = smoothstep(0.42, 0.75, vnoise(p * 0.45 + 31.0));
		col *= mix(1.0, 0.72, alt * (v_kind == 9 ? 1.0 : 0.5));
		col *= 1.0 - 0.3 * exp(-max(hoch, 0.0) * 1.4);
	} else if (v_kind == 2) {
		// Scheibe: dunkler Raum, Vorhang, nachts Licht; Zusatz = Würfel je Fenster. Helle Farbe = Leuchte (Laterne, Wandlampe)
		if (COLOR.r > 0.5) {
			col = lin(COLOR.rgb) * 0.8;
			emit = lin(COLOR.rgb) * (0.35 + 3.0 * probe_nacht);
			rough = 0.4;
		} else {
			float w = UV2.y;
			vec3 stoff = mix(vec3(0.5, 0.47, 0.41), mix(vec3(0.45, 0.2, 0.1), vec3(0.2, 0.26, 0.3), fract(w * 31.0)), step(0.62, fract(w * 13.0)));
			float falten = 0.82 + 0.18 * sin(p.x * 48.0 + sin(p.x * 15.0));
			float zu = fract(w * 7.0) < 0.55 ? smoothstep(0.35, 0.42, abs(fract(p.x * 0.8 + w * 5.0) - 0.5) * 2.0) : 0.0;
			float an = step(fract(w * 17.0), lit_share) * probe_nacht;
			vec3 raum = mix(vec3(0.018, 0.019, 0.022), stoff * falten * 0.35, zu);
			vec3 warm = mix(vec3(1.0, 0.62, 0.3), vec3(1.0, 0.85, 0.62), fract(w * 23.0));
			emit = warm * mix(vec3(0.35), stoff * falten * 1.3, zu) * an * 0.75;
			col = raum;
			rough = 0.07;
			spec = 0.5;
			vec3 r = reflect(-VIEW, normalize(NORMAL));
			vec3 rw = (INV_VIEW_MATRIX * vec4(r, 0.0)).xyz + (vec3(vnoise(p * 1.7), vnoise(p.yx * 1.5 + 3.0), 0.5) - 0.5) * 0.035;
			emit += stadt_spiegel(rw) * schlick(0.055, dot(normalize(NORMAL), VIEW)) * probe * 0.9;
		}
	} else if (v_kind == 3) {
		rough = 0.42 + 0.14 * gross;
		spec = 0.42;
		col *= 0.92 + 0.12 * gross;
		if (UV2.y > 0.1) {
			// Ölsockel: leicht wellig, glänzt
			rough = 0.3 + 0.1 * vnoise(p * 9.0);
			neig = vec2(vnoise(p * 7.0) - 0.5, vnoise(p * 7.0 + 9.0) - 0.5) * 0.09;
			col *= 1.0 - 0.25 * exp(-max(hoch, 0.0) * 4.0);
		}
		col *= 1.0 - 0.18 * exp(-max(hoch, 0.0) * 5.0);
	} else if (v_kind == 4) {
		float t = p.y / 0.095;
		float f = fract(t);
		float rille = smoothstep(0.0, 0.16, f) * (1.0 - smoothstep(0.9, 1.0, f));
		col *= mix(1.0, 0.62 + 0.38 * rille, nah) * (0.93 + 0.1 * gross);
		neig.y = (f - 0.5) * 0.5 * nah;
		rough = 0.45;
		spec = 0.4;
		col *= mix(vec3(1.0), vec3(0.62, 0.58, 0.52), exp(-max(hoch, 0.0) * 3.0) * (0.4 + 0.6 * vnoise(p * vec2(4.0, 2.0))));
	} else if (v_kind == 5) {
		vec2 q = vec2(p.x / 0.28, p.y / 0.16);
		q.x += 0.5 * mod(floor(q.y), 2.0);
		vec2 f = fract(q);
		float r = hash21(floor(q));
		col *= mix(1.0, (0.78 + 0.44 * r) * (0.62 + 0.38 * smoothstep(0.0, 0.14, f.y)) * (0.75 + 0.25 * smoothstep(0.0, 0.05, min(f.x, 1.0 - f.x))), nah * 0.9 + 0.1);
		neig = (vec2(r, fract(r * 7.0)) - 0.5) * 0.14;
		rough = 0.55;
	} else if (v_kind == 6) {
		// Streifen der Markise: rot, blau, schmal, auf hellem Stoff
		float s = fract(p.x / 0.26);
		vec3 rot = lin(vec3(0.62, 0.24, 0.22));
		vec3 blau = lin(vec3(0.24, 0.33, 0.52));
		float aa = px / 0.26 + 0.005;
		float a = smoothstep(0.08 - aa, 0.08 + aa, s) * (1.0 - smoothstep(0.24 - aa, 0.24 + aa, s));
		float b = smoothstep(0.52 - aa, 0.52 + aa, s) * (1.0 - smoothstep(0.62 - aa, 0.62 + aa, s));
		float c = smoothstep(0.7 - aa, 0.7 + aa, s) * (1.0 - smoothstep(0.73 - aa, 0.73 + aa, s));
		col = mix(col, rot, a);
		col = mix(col, blau, max(b, c));
		col *= 0.8 + 0.25 * gross;
		rough = 0.95;
	} else if (v_kind == 8) {
		// Drahtglas: grünlich, trüb, dahinter Schimmer der Durchfahrt
		vec2 g = abs(fract(p / 0.025) - 0.5) * 0.025;
		float draht = 1.0 - smoothstep(0.0006, 0.0012 + px, min(0.0125 - g.x, 0.0125 - g.y));
		col = mix(col * (0.8 + 0.3 * vnoise(p * 22.0)), vec3(0.03), draht * nah * 0.8);
		rough = 0.18;
		spec = 0.5;
		emit = vec3(0.9, 0.62, 0.34) * 0.12 * probe_nacht;
		vec3 r = reflect(-VIEW, normalize(NORMAL));
		emit += stadt_spiegel((INV_VIEW_MATRIX * vec4(r, 0.0)).xyz) * schlick(0.05, dot(normalize(NORMAL), VIEW)) * probe * 0.5;
	} else if (v_kind == 10) {
		rough = 0.7;
		col *= 0.85 + 0.2 * vnoise(p * 9.0);
		emit = col * vec3(1.0, 0.78, 0.55) * (0.1 + 0.85 * probe_nacht);
	} else {
		vec3 c = mat_farbe(p / 3.1, M_ASPHALT);
		vec3 s = mat_flaeche(p / 3.1, M_ASPHALT);
		float glatt = UV2.y;
		col *= mix(vec3(1.0), c, probe * mix(0.8, 0.3, glatt)) * (0.82 + 0.3 * vnoise(p * 0.5 + 2.0));
		col *= 1.0 - 0.3 * smoothstep(0.62, 0.85, vnoise(p * 1.3 + 17.0)) * glatt;
		neig = s.xy * mix(1.0, 0.25, glatt) * probe;
		rough = mix(0.9, 0.62, glatt);
	}
	// Nässe: nur, was im Freien liegt (Durchfahrt und Garage bleiben trocken: Glätte 0,5 und Räume haben keinen Himmel)
	float nass = wetness * (v_kind == 11 && UV2.y > 0.45 ? 0.15 : 1.0) * (v_kind == 10 ? 0.0 : 1.0);
	col *= 1.0 - nass * (boden ? 0.4 : 0.14);
	rough = mix(rough, min(rough, boden ? 0.16 : 0.5), nass * (boden ? 0.9 : 0.5));
	if (dot(neig, neig) > 1e-6) {
		NORMAL = mat_kippen(normalize(NORMAL), VERTEX, p, neig);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = emit;
}
