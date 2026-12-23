// Flächen der Innenräume aus Weltkoordinaten: Fliesen, Dielen, Linoleum, halbhohe Wandverkleidung, Tapetenstreifen, Deckenplatten.
// Flach geschattet; feine Muster blenden in der Ferne zum Mittelwert aus (kein Flimmern). Seit Auftrag 64 mit echter Struktur (Putz, Holz aus
// material.gdshaderinc), Laufspuren, Flecken und einem Hauch Spiegelung auf glattem Boden; Stufe niedrig behält das alte Bild.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

// 0 glatt, 1 Bodenfliesen (c2 als zweite Farbe im Schachbrett), 2 Dielen, 6 Linoleum mit Sprenkeln, 7 Deckenplatten,
// 10 Wand: unten Fliesen (c2), oben glatt (c1), 11 Wand: unten Holzvertäfelung (c2), oben glatt, 12 Wand: Streifen c1/c2,
// 13 Wand: unten glatt (c2), oben glatt (c1) mit Zierleiste in c3
uniform int pattern = 0;
uniform vec4 c1 : source_color = vec4(0.8, 0.8, 0.78, 1.0);
uniform vec4 c2 : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 c3 : source_color = vec4(0.2, 0.2, 0.2, 1.0);   // Fugen, Leisten
uniform float scale = 0.3;      // Kachelbreite, Brettbreite, Streifenbreite in Metern
uniform float trim_h = 1.2;     // Höhe der Wandverkleidung
uniform float roughness = 0.8;

instance uniform vec4 room_at = vec4(0.0);      // Lage (xyz) und Drehung eines Raums, der im Haus steht (Auftrag 62): Muster folgen dem Raum

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - room_at.xyz;
	float cs = cos(room_at.w);
	float sn = sin(room_at.w);
	v_world.xz = vec2(cs * v_world.x - sn * v_world.z, sn * v_world.x + cs * v_world.z);
}

void fragment() {
	vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(fn, VIEW) < 0.0 ? -fn : fn;
	vec3 wn = normalize(cross(dFdx(v_world), dFdy(v_world)) + vec3(0.0, 0.0, 1e-12));
	bool horizontal = abs(wn.y) > 0.7;
	vec2 uv = horizontal ? v_world.xz : vec2(abs(wn.x) > abs(wn.z) ? v_world.z : v_world.x, v_world.y);
	float px = max(length(dFdx(uv)), length(dFdy(uv)));
	float f_line = 1.0 - smoothstep(0.006, 0.03, px);       // Fugen (1 bis 2 cm breit)
	float f_grain = 1.0 - smoothstep(0.01, 0.05, px);
	vec3 col = c1.rgb;
	float rough = roughness;
	float n1 = vnoise(uv * 2.3 + 11.0);
	float shade = 0.97 + 0.05 * n1;
	float echt = probe_maske();                             // 1 = mit Struktur
	vec2 kipp = vec2(0.0);                                  // Neigung der Normalen (Fläche)
	vec2 kipp_uv = uv;
	float fuge = 0.0;

	if (pattern == 1 && horizontal) {
		vec2 g = uv / scale;
		vec2 cell = floor(g);
		vec2 f = fract(g);
		vec2 e = min(f, 1.0 - f) * scale;
		float edge = min(e.x, e.y);
		float checker = mod(cell.x + cell.y, 2.0);
		col = mix(c1.rgb, c2.rgb, checker);
		float tone = hash21(cell + 3.0);
		col *= 0.94 + 0.1 * tone;
		float gm = (1.0 - smoothstep(0.004, 0.004 + max(px, 0.004), edge)) * f_line;
		col = mix(col, c3.rgb, gm);
		rough = mix(0.45, 0.8, gm);
		fuge = gm;
		if (echt > 0.0) {                                   // jede Fliese liegt etwas anders, Fugen sind ungleich dunkel
			col *= mix(1.0, 0.72 + 0.28 * vnoise(uv * 5.0), gm);
			kipp = (vec2(hash21(cell + 7.0), hash21(cell + 9.0)) - 0.5) * 0.05;
		}
	} else if (pattern == 2 && horizontal) {
		float row = floor(uv.y / scale);
		float len = 1.3;
		float off = hash11(row * 1.7) * len;
		float ax = uv.x + off;
		float cx = floor(ax / len);
		float plank = hash21(vec2(cx, row));
		col = mix(c1.rgb, c2.rgb, plank);
		float fy = fract(uv.y / scale) * scale;
		float fx = fract(ax / len) * len;
		float gap = min(min(fy, scale - fy), min(fx, len - fx));
		float grain = mix(0.5, vnoise(vec2(ax * 2.2, uv.y * 38.0 + plank * 9.0)), f_grain);
		col *= 0.9 + 0.2 * grain;
		float gm = (1.0 - smoothstep(0.003, 0.003 + max(px, 0.003), gap)) * f_line;
		if (echt > 0.0) {
			vec2 w = vec2(ax * 0.55 + plank * 7.3, uv.y * 1.1 + plank * 3.1);
			vec3 holz = mat_farbe(w, M_HOLZ);
			vec3 fl = mat_flaeche(w, M_HOLZ);
			col = mix(c1.rgb, c2.rgb, plank) * mix(vec3(1.0), clamp(holz, 0.35, 1.7), 0.75);
			kipp = fl.xy * 0.5;
			kipp_uv = w;
			rough = 0.62;
		}
		col = mix(col, c3.rgb, gm * 0.8);
		rough = 0.55;
		fuge = gm;
	} else if (pattern == 6 && horizontal) {
		float sp = hash21(floor(uv * 45.0));
		float dots = step(0.9, sp) * f_grain;
		col = mix(c1.rgb, c2.rgb, dots * 0.8);
		vec2 g = uv / (scale * 4.0);
		vec2 e = min(fract(g), 1.0 - fract(g)) * scale * 4.0;
		float gm = (1.0 - smoothstep(0.004, 0.004 + max(px, 0.004), min(e.x, e.y))) * f_line;
		col = mix(col, c3.rgb, gm * 0.5);
		rough = 0.35;
	} else if (pattern == 7 && horizontal) {
		vec2 g = uv / scale;
		vec2 e = min(fract(g), 1.0 - fract(g)) * scale;
		float gm = (1.0 - smoothstep(0.006, 0.006 + max(px, 0.006), min(e.x, e.y))) * f_line;
		col = mix(c1.rgb, c3.rgb, gm * 0.7);
	} else if (!horizontal && pattern >= 10) {
		float h = v_world.y;
		bool low = h < trim_h;
		float edge_h = abs(h - trim_h);
		if (pattern == 10) {
			if (low) {
				vec2 g = vec2(uv.x, h) / scale;
				vec2 cell = floor(g);
				vec2 f = fract(g);
				vec2 e = min(f, 1.0 - f) * scale;
				col = c2.rgb * (0.95 + 0.08 * hash21(cell + 5.0));
				float gm = (1.0 - smoothstep(0.004, 0.004 + max(px, 0.004), min(e.x, e.y))) * f_line;
				col = mix(col, c3.rgb, gm);
				rough = mix(0.3, 0.7, gm);
			}
			float band = 1.0 - smoothstep(0.02, 0.03 + px, edge_h);
			col = mix(col, c3.rgb, band);
		} else if (pattern == 11) {
			if (low) {
				float bx = uv.x / scale;
				float fx = fract(bx) * scale;
				float groove = min(fx, scale - fx);
				float tone = hash11(floor(bx) * 3.1);
				col = c2.rgb * (0.88 + 0.2 * tone);
				float grain = mix(0.5, vnoise(vec2(uv.x * 40.0, h * 3.0 + tone * 20.0)), f_grain);
				col *= 0.92 + 0.14 * grain;
				float gm = (1.0 - smoothstep(0.004, 0.004 + max(px, 0.004), groove)) * f_line;
				col = mix(col, c3.rgb, gm * 0.8);
				rough = 0.5;
			}
			float band = 1.0 - smoothstep(0.035, 0.045 + px, edge_h);
			col = mix(col, c3.rgb, band);
		} else if (pattern == 12) {
			float s = floor(uv.x / scale);
			float st = mod(s, 2.0);
			col = mix(c1.rgb, c2.rgb, mix(0.5, st, f_line));
			float rail = 1.0 - smoothstep(0.025, 0.035 + px, abs(h - trim_h));
			if (h < trim_h) {
				col = c3.rgb * (0.9 + 0.15 * n1);
			}
			col = mix(col, c3.rgb * 1.3, rail);
		} else if (pattern == 13) {
			if (low) {
				col = c2.rgb;
			}
			float band = 1.0 - smoothstep(0.02, 0.03 + px, edge_h);
			col = mix(col, c3.rgb, band);
		}
	}
	bool glatt_oben = !horizontal && (v_world.y > trim_h || pattern == 13);
	if (echt > 0.0) {
		if (!horizontal && (pattern == 0 || pattern == 13 || glatt_oben)) {        // Putz unter der Farbe
			vec2 w = uv * 0.55;
			col *= mix(vec3(1.0), clamp(mat_farbe(w, M_PUTZ), 0.6, 1.4), 0.38);
			kipp = mat_flaeche(w, M_PUTZ).xy * 0.55;
			kipp_uv = w;
			rough = 0.85;
		} else if (!horizontal && pattern == 11) {                                  // Täfelung: Maserung senkrecht, Bretter verschieden
			float brett = hash11(floor(uv.x / 0.14) + 3.0);
			vec2 w = vec2(uv.y * 0.6 + brett * 5.0, uv.x * 1.2);
			col *= mix(vec3(1.0), clamp(mat_farbe(w, M_HOLZ), 0.4, 1.6), 0.6) * (0.92 + 0.16 * brett);
			kipp = mat_flaeche(w, M_HOLZ).xy * 0.4;
			kipp_uv = w;
			rough = 0.5;
		}
		if (horizontal) {
			// Laufspuren: matte, dunklere Bahnen, Kratzer von Stühlen, einzelne Flecken; an den Fugen sammelt sich Dreck
			float weg = smoothstep(0.35, 0.75, vnoise(uv * vec2(0.9, 0.55) + 4.0));
			float fleck = smoothstep(0.80, 0.95, vnoise(uv * 3.1 + 20.0)) * vnoise(uv * 14.0);
			float k = abs(vnoise(uv * vec2(2.0, 1.3) + 40.0) - 0.5);
			float kratz = (1.0 - smoothstep(0.0, 0.012, k)) * step(0.62, vnoise(uv * 1.7 + 60.0)) * f_grain;
			if (pattern == 7) {
				float alt = 0.45 * smoothstep(0.80, 0.95, vnoise(uv * 0.8 + 9.0));       // Wasserfleck in der Deckenplatte
				col *= mix(vec3(1.0), vec3(0.93, 0.87, 0.76), alt);
			} else if (v_world.y > 1.8) {                    // Decke aus Putz: niemand läuft darauf, nur ein Hauch vergilbt
				vec2 w = uv * 0.55;
				col *= mix(vec3(1.0), clamp(mat_farbe(w, M_PUTZ), 0.6, 1.4), 0.2) * mix(vec3(1.0), vec3(0.97, 0.94, 0.88), weg * 0.5);
				rough = 0.9;
			} else {
				col *= (1.0 - 0.13 * weg) * (1.0 - 0.30 * fleck) * (1.0 + 0.16 * kratz);
				rough = clamp(rough + 0.16 * weg + 0.2 * kratz - 0.05, 0.2, 1.0);
			}
		} else {
			// Unten Schuhspuren, oben vergilbt, dazwischen hellere Stellen, wo etwas hing
			float tritt = smoothstep(0.30, 0.0, v_world.y) * smoothstep(0.45, 0.8, vnoise(uv * vec2(3.0, 6.0)));
			float gilb = smoothstep(1.6, 2.9, v_world.y) * (0.4 + 0.6 * vnoise(uv * 0.9 + 30.0));
			float lauf = smoothstep(0.74, 0.92, vnoise(vec2(uv.x * 5.0, uv.y * 0.35) + 70.0));
			col *= (1.0 - 0.26 * tritt) * mix(vec3(1.0), vec3(0.97, 0.94, 0.87), gilb) * (1.0 - 0.07 * lauf);
			float stoss = smoothstep(0.87, 0.93, vnoise(uv * vec2(4.0, 7.0) + 90.0)) * smoothstep(1.3, 0.5, v_world.y) * f_grain;
			col = mix(col, col * 1.25 + 0.04, stoss * 0.6);
		}
		if (dot(kipp, kipp) > 0.0) {
			NORMAL = mat_kippen(NORMAL, VERTEX, kipp_uv, kipp * (1.0 - smoothstep(4.0, 11.0, -VERTEX.z)));
		}
		// Glatter Boden spiegelt flach angesehen etwas Decke und Fenster
		float blank = 1.0 - smoothstep(0.2, 0.75, rough);
		float f = schlick(0.03, dot(NORMAL, VIEW));
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		EMISSION = mix(vec3(0.16, 0.14, 0.12), vec3(0.62, 0.58, 0.52), smoothstep(0.0, 0.7, r.y)) * blank * f * 0.55 * (1.0 - fuge);
	}
	// Schmutz am Boden der Wand und leichtes Rauschen
	if (!horizontal) {
		shade *= 0.88 + 0.12 * smoothstep(0.0, 0.5, v_world.y);
	}
	ALBEDO = col * shade;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
