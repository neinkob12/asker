shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx, ambient_light_disabled;
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/material.gdshaderinc"
// Oberflächen der U-Bahn-Station (scripts/underground, tools/underground_kit.py). Das Licht der Röhren ist vorausberechnet: UV2 zeigt ins
// Lichtbild (rgb = Lampen, a = Tageslicht durch Oberlicht und Treppen, gespeichert als Wurzel mit Faktor 4). COLOR = Farbe, COLOR.a = Art.

uniform sampler2D licht : filter_linear, repeat_disable;
uniform sampler2D schilder : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 himmel = vec3(0.5);            // Tageslicht, das oben ankommt
uniform float strom = 1.0;                  // Lampen: 1 an, Flackern macht der Shader
uniform vec4 leute[24];                     // Füße der Figuren in der Nähe (xyz) und Halbmesser: weicher Schatten am Boden
uniform int leute_zahl = 0;
uniform sampler2D spiegel : source_color, filter_linear_mipmap, repeat_disable;   // Decken von unten: R Halle, G Bahnsteig, B Himmel
uniform vec4 sp_u;                          // Achse u der Station (xz) und Ursprung (xz)
uniform vec2 sp_v;
uniform vec4 sp_rect;
uniform vec2 sp_decke;
uniform vec4 oval;                          // Halle: Mitte u, halbe Länge, halbe Breite
uniform vec2 wand_y;                        // Leuchtwände: Unter- und Oberkante
uniform vec2 wand_west[3];                  // von u bis u
uniform vec2 wand_east[3];
uniform vec2 stuetzen[10];                  // Mitten der Stützen (xz)

const float HELL = 3.5;                     // Belichtung des vorausberechneten Lichts

varying vec3 welt;
varying vec3 wnrm;
varying flat float art;

void vertex() {
	welt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	art = floor(COLOR.a * 16.0);
}

float fuge(vec2 uv, vec2 size, float w, vec2 fw) {
	vec2 g = abs(fract(uv / size) - 0.5) * size;
	vec2 d = size * 0.5 - g;
	vec2 l = 1.0 - smoothstep(vec2(w), vec2(w) + fw * 1.2 + 0.0005, d);
	return max(l.x * min(1.0, w * 3.0 / fw.x), l.y * min(1.0, w * 3.0 / fw.y));
}

// Spiegelung in der Halle: Der Strahl trifft eine Stütze oder die Wand; leuchtet sie dort, kommt ihr Licht zurück, je rauer, desto weicher.
vec3 halle_spiegel(vec3 p, vec3 r, float rough) {
	vec2 q = vec2(dot(p.xz - sp_u.zw, sp_u.xy), dot(p.xz - sp_u.zw, sp_v)) - vec2(oval.x, 0.0);
	vec2 d = vec2(dot(r.xz, sp_u.xy), dot(r.xz, sp_v));
	vec2 a = q / oval.yz, b = d / oval.yz;
	float bb = max(dot(b, b), 1e-5), ab = dot(a, b);
	float t = (-ab + sqrt(max(ab * ab - bb * (dot(a, a) - 1.0), 0.0))) / bb;
	float dl = max(length(d), 1e-4);
	float schatten = 1.0;
	vec3 saeule = vec3(0.0);
	for (int i = 0; i < 10; i++) {
		vec2 c = stuetzen[i] - p.xz;
		float s = dot(c, r.xz) / (dl * dl);
		if (s > 0.0 && s < t) {
			float quer = length(c - r.xz * s);
			float hoch = p.y + r.y * s;
			float dick = 0.56 + max(0.0, hoch + 2.35) * 1.25;
			float w = 1.0 - smoothstep(dick - rough * s * 0.12, dick + 0.03 + rough * s * 0.2, quer);
			w *= step(hoch, -1.0);
			schatten *= 1.0 - w;
			saeule = max(saeule, vec3(0.62, 0.57, 0.48) * w);
		}
	}
	float u = q.x + d.x * t + oval.x, y = p.y + r.y * t;
	float weich = 0.06 + rough * t * 0.35;
	float an = 0.0;
	bool west = q.y + d.y * t > 0.0;
	for (int i = 0; i < 3; i++) {
		vec2 g = west ? wand_west[i] : wand_east[i];
		an = max(an, smoothstep(g.x - weich, g.x + weich, u) * (1.0 - smoothstep(g.y - weich, g.y + weich, u)));
	}
	an *= smoothstep(wand_y.x - weich, wand_y.x + weich, y) * (1.0 - smoothstep(wand_y.y - weich, wand_y.y + weich, y));
	return vec3(0.86, 0.95, 1.0) * an * 1.5 * schatten * strom + saeule;
}

void fragment() {
	vec4 lm = texture(licht, UV2);
	lm = lm * lm * 4.0;
	vec3 light = lm.rgb * (HELL * strom) + lm.a * himmel * HELL;
	light *= 1.25 / (1.0 + 0.3 * max(light.r, max(light.g, light.b)));      // weiche Schulter: helle Stellen behalten Zeichnung
	vec3 col = COLOR.rgb;
	vec2 fw = fwidth(UV) + 1e-5;
	float weit = clamp(length(fw) * 6.0, 0.0, 1.0);
	float rough = 0.85, spec = 0.3, metal = 0.0;
	vec3 em = vec3(0.0);
	float up = step(0.7, wnrm.y);
	float gross = vnoise(UV * 0.31 + welt.y * 0.2);
	float fein = vnoise(UV * 5.0);
	if (art < 0.5) {                        // Beton: Schalung, Wasserläufe
		vec3 t = probe_guete > 0 ? mat_farbe(UV * 0.4, M_PUTZ_RAU) / MAT_MEAN : vec3(0.9 + 0.2 * fein);
		col *= mix(vec3(1.0), t, 0.45) * (0.82 + 0.3 * gross);
		col *= 1.0 - 0.35 * fuge(UV, vec2(2.4, 1.2), 0.008, fw) * (1.0 - weit);
		float lauf = smoothstep(0.62, 0.95, vnoise(vec2(UV.x * 3.0, UV.y * 0.25))) * (1.0 - abs(wnrm.y));
		col *= 1.0 - 0.3 * lauf;
	} else if (art < 1.5) {                 // Kunststein mit Körnern, blank gelaufen
		float k = vnoise(UV * 95.0) * 0.65 + vnoise(UV * 41.0 + 3.0) * 0.35;
		vec3 korn = vec3(1.0) * (0.72 + 0.75 * smoothstep(0.55, 0.75, k) - 0.25 * smoothstep(0.38, 0.25, k));
		col *= mix(korn, vec3(0.95), clamp(fw.x * 90.0, 0.0, 1.0));
		col *= 0.78 + 0.34 * gross;
		col *= 1.0 - 0.4 * fuge(UV, vec2(3.0), 0.005, fw);
		float fleck = smoothstep(0.74, 0.9, vnoise(UV * 0.9 + 7.0));
		col *= 1.0 - 0.28 * fleck;
		rough = mix(0.17, 0.42, fleck) + 0.05 * gross;
		spec = 0.55;
	} else if (art < 2.5) {                 // Granitplatten im Verband, mit Regenläufen
		vec2 g = vec2(1.25, 0.62);
		float reihe = floor(UV.y / g.y);
		vec2 q = vec2(UV.x + reihe * 0.42, UV.y);
		float f = fuge(q, g, 0.003, fw);
		float k = vnoise(UV * 130.0) * 0.6 + vnoise(UV * 60.0 + 5.0) * 0.4;
		col *= mix(0.62 + 0.76 * k, 1.0, clamp(fw.x * 80.0, 0.0, 1.0)) * (0.86 + 0.2 * hash21(floor(q / g))) * (0.86 + 0.24 * gross);
		col *= 1.0 - 0.3 * smoothstep(0.55, 0.9, vnoise(vec2(UV.x * 5.0, UV.y * 0.3)));
		col *= 1.0 - 0.55 * f;
		rough = 0.62;
	} else if (art < 3.5) {                 // lackierte Tafeln 1,2 × 0,6 m mit Schattenfuge
		vec2 g = vec2(1.2, 0.6);
		vec2 z = floor(UV / g);
		float f = fuge(UV, g, 0.006, fw);
		col *= 0.88 + 0.16 * hash21(z) + 0.1 * (gross - 0.5);
		vec2 q = fract(UV / g);
		col *= 1.0 - 0.16 * smoothstep(0.35, 0.0, q.y) * vnoise(UV * vec2(4.0, 1.5));
		col *= 1.0 - 0.8 * f;
		rough = 0.24 + 0.2 * fein;
		spec = 0.5;
	} else if (art < 4.5) {                 // Metall, gebürstet
		col *= 0.8 + 0.25 * vnoise(vec2(UV.x * 2.0, UV.y * 60.0)) * (1.0 - weit) + 0.1 * gross;
		rough = 0.34;
		metal = 0.75;
		spec = 0.6;
	} else if (art < 5.5) {                 // Röhre
		em = COLOR.rgb * 2.4 * strom;
		float s = hash21(floor(MODEL_MATRIX[3].xz) + floor(UV2 * 97.0));
		col = vec3(0.6);
	} else if (art < 6.5) {                 // glatter Lack
		col *= 0.92 + 0.12 * gross;
		rough = 0.35;
	} else if (art < 7.5) {                 // Gleisbett, Bremsstaub, Schotterkorn
		float k = vnoise(UV * 14.0) * 0.6 + vnoise(UV * 41.0) * 0.4;
		col *= mix(0.55 + 0.8 * k, 0.95, weit) * (0.6 + 0.6 * gross);
		rough = 0.95;
	} else if (art < 8.5) {                 // Leitstreifen: Rippen in Laufrichtung
		float r = abs(fract(UV.y / 0.05) - 0.5) * 2.0;
		col *= mix(0.62 + 0.45 * smoothstep(0.2, 0.6, r), 0.85, clamp(fw.y * 30.0, 0.0, 1.0)) * (0.7 + 0.3 * gross);
		rough = 0.7;
	} else if (art < 9.5) {                 // Schild oder Plakat, schwach von hinten beleuchtet
		col = texture(schilder, UV).rgb;
		em = col * 0.35 * strom;
		rough = 0.3;
	} else if (art < 10.5) {                // Milchglas des Oberlichts
		em = himmel * 0.9 + vec3(0.05, 0.055, 0.06) * strom;
		col = vec3(0.5);
		rough = 0.25;
	} else if (art < 11.5) {                // Holz
		float m = vnoise(vec2(UV.x * 1.5, UV.y * 34.0));
		col *= 0.65 + 0.6 * m;
		rough = 0.5;
	} else if (art > 14.5) {                // glatter Sichtbeton: Röhre und Stützen, weiche Wolken, Läufer, Poren, Ringfugen
		vec2 c = vec2(dot(welt.xz, sp_u.xy) + dot(welt.xz, sp_v) * 0.7, welt.y);
		vec3 t = probe_guete > 0 ? mat_farbe(c * 0.35, M_PUTZ_RAU) / MAT_MEAN : vec3(1.0);
		float wolke = vnoise(c * vec2(0.7, 0.45)) * 0.6 + vnoise(c * vec2(2.3, 1.1) + 4.0) * 0.4;
		col *= mix(vec3(1.0), t, 0.3) * (0.68 + 0.6 * wolke);
		col *= 1.0 - 0.32 * smoothstep(0.55, 0.92, vnoise(vec2(c.x * 4.5, c.y * 0.22))) * (1.0 - abs(wnrm.y));
		col *= 1.0 - 0.4 * smoothstep(0.88, 0.94, vnoise(c * 34.0)) * (1.0 - clamp(fw.x * 40.0, 0.0, 1.0));
		float r = abs(fract(UV.x / 1.5) - 0.5) * 1.5;       // Fuge bei 0,75 m und dann alle 1,5 m (Stützenflächen sind schmaler)
		col *= 1.0 - 0.45 * (1.0 - smoothstep(0.008, 0.008 + fw.x * 1.3, r)) * min(1.0, 0.03 / fw.x);
		rough = 0.7;
	} else if (art > 13.5) {                // Milchglas, von hinten beleuchtet: je Tafel zwei Röhren, dunkle Fuge
		float r = 0.72 + 0.28 * sin(UV.x * 4.2 + 0.6) * sin(UV.x * 4.2 + 0.6);
		em = vec3(0.86, 0.95, 1.0) * strom * 0.6 * r * (0.7 + 0.3 * smoothstep(0.0, 0.7, UV.y) * smoothstep(3.5, 2.7, UV.y)) * (0.9 + 0.14 * hash21(floor(UV2 * 60.0)));
		float f = 1.0 - smoothstep(0.02, 0.02 + fw.x * 1.3, UV.x);
		em *= 1.0 - 0.85 * f;
		col = vec3(0.4);
		rough = 0.12;
		spec = 0.5;
	} else if (art > 12.5) {                // gelochte Metalldecke in Tafeln
		vec2 g = vec2(2.4, 1.2);
		float f = fuge(UV, g, 0.018, fw);
		vec2 l = (fract(UV / 0.03) - 0.5) * 2.0;
		float loch = 1.0 - smoothstep(0.4, 0.6, length(l));
		col *= mix(1.12 - 0.5 * loch, 0.95, clamp(fw.x * 55.0, 0.0, 1.0)) * (0.9 + 0.16 * hash21(floor(UV / g)));
		col *= 1.0 - 0.85 * f;
		light *= welt.y < -6.0 ? 0.74 : 1.0;      // die niedrige Bahnsteigdecke liegt dicht an den Leuchten
		rough = 0.38;
		metal = 0.3;
		spec = 0.6;
	} else {                                // Granit, Stufen: hell gesprenkelt, in der Mitte dunkler vom Laufen
		float k = vnoise(UV * 120.0);
		col *= mix(0.7 + 0.6 * k, 1.0, clamp(fw.x * 90.0, 0.0, 1.0)) * (0.8 + 0.3 * gross);
		rough = 0.6;
	}
	// weicher Schatten unter den Leuten
	if (up > 0.5) {
		float s = 1.0;
		for (int i = 0; i < leute_zahl; i++) {
			vec3 d = welt - leute[i].xyz;
			float a = max(0.0, 1.0 - abs(d.y) * 0.9);
			float q = dot(d.xz, d.xz) / (leute[i].w * leute[i].w);
			s *= 1.0 - 0.62 * a * exp(-q * 1.6);
		}
		light *= s;
	}
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = spec;
	EMISSION = col * light + em;
	// blanker Boden: der Blick prallt ab und trifft das Bild der Decke; je rauer und weiter, desto weicher
	if (up > 0.5 && rough < 0.6) {
		vec3 r = reflect(-normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), vec3(0.0, 1.0, 0.0));
		r.xz += (vec2(vnoise(welt.xz * 3.1), vnoise(welt.zx * 2.7 + 9.0)) - 0.5) * 0.004;
		bool halle = welt.y > -6.0;
		float h = (halle ? sp_decke.x : sp_decke.y) - welt.y;
		float t = h / max(r.y, 0.03);
		vec2 q = welt.xz + r.xz * t - sp_u.zw;
		vec2 uv = (vec2(dot(q, sp_u.xy), dot(q, sp_v)) - sp_rect.xy) / sp_rect.zw;
		vec2 in_ = step(vec2(0.0), uv) * step(uv, vec2(1.0));
		float lod = log2(1.0 + rough * t * 2.4);
		vec3 b = textureLod(spiegel, uv, lod).rgb;
		float glanz = (halle ? b.r : b.g) * 8.0 * strom;
		vec3 g = vec3(0.88, 0.96, 1.0) * glanz + (halle ? b.b : 0.0) * himmel * 1.4;
		float f = schlick(0.045, clamp(r.y, 0.0, 1.0)) * (1.0 - rough);
		EMISSION += g * f * in_.x * in_.y;
		if (halle && probe_guete > 0) {
			EMISSION += halle_spiegel(welt, r, rough) * f * 0.7;
		}
	} else if (art > 12.5 && art < 13.5 && welt.y > -4.0) {      // die Metalldecke der Halle spiegelt die Wände matt
		vec3 r = reflect(-normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), vec3(0.0, -1.0, 0.0));
		r.xz += (vec2(vnoise(welt.xz * 2.1), vnoise(welt.zx * 1.7 + 9.0)) - 0.5) * 0.03;
		EMISSION += halle_spiegel(welt, r, 0.4) * col * 1.1 * (0.35 + 0.65 * pow(1.0 - clamp(-r.y, 0.0, 1.0), 2.0));
	}
}
