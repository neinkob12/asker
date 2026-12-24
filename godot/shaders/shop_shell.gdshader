// Boden, Wände und Decke der neu eingerichteten Läden (Auftrag 64, ShopModels.shell): Fliesen mit Fugen, Dielen, Putz, Vertäfelung, dazu Laufspuren.
// Gerechnet wird in Metern des Raums (Lage der Ecke + `versatz` des Netzes), darum passen Fugen über Wandstücke hinweg.
shader_type spatial;
render_mode cull_back;

#include "shop_model.gdshaderinc"

uniform int art = 0;                       // 0 glatt/Putz, 1 Fliesen, 2 Dielen, 3 Kunststein, 4 Deckenplatten
uniform vec3 farbe1 : source_color = vec3(0.8);
uniform vec3 farbe2 : source_color = vec3(0.7);
uniform vec3 fuge : source_color = vec3(0.3);
uniform vec2 mass = vec2(0.3, 0.3);        // Fliese oder Diele (m)
uniform float reihe = 0.0;                 // Versatz jeder zweiten Reihe (0,5 = Verband)
uniform float schach = 0.0;                // 1 = Schachbrett aus farbe1/farbe2, 0 = gewürfelt gemischt
uniform float rau = 0.5;
uniform int sockel_art = 0;                // Wand unten: 0 nichts, 1 Fliesen, 2 Holzvertäfelung
uniform float sockel_h = 1.2;
uniform vec3 sockel1 : source_color = vec3(0.8);
uniform vec3 sockel2 : source_color = vec3(0.7);
uniform vec3 sockel_fuge : source_color = vec3(0.4);
uniform vec2 sockel_mass = vec2(0.2, 0.1);
uniform float sockel_reihe = 0.5;
uniform float sockel_rau = 0.18;
uniform vec4 weg = vec4(0.0, 99.0, 0.0, 0.0);      // Laufspur: Tür x, Tür z, Querweg z, Stärke
uniform float fett = 0.0;
uniform sampler2DArray oberflaechen : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray putz : source_color, filter_linear_mipmap_anisotropic, repeat_enable;       // assets/materials/farbe.jpg, Mittel 0,35
uniform sampler2DArray putz_relief : filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform vec3 versatz = vec3(0.0);

varying vec3 v_ort;
varying vec3 v_n;

void vertex() {
	v_ort = VERTEX + versatz;
	v_n = NORMAL;
}

float wurf(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

// Fliesen: rgb = Farbe, a = 1 auf der Fliese, 0 in der Fuge; `n` bekommt Fase und leichte Schieflage jeder Fliese
vec4 fliesen(vec2 p, vec2 m, float r, vec3 a, vec3 b, vec3 f, float brett, inout vec2 n, float nah) {
	vec2 q = p / m;
	float zeile = floor(q.y);
	q.x += mod(zeile, 2.0) * r;
	vec2 z = floor(q);
	vec2 fr = fract(q);
	vec2 d2 = min(fr, 1.0 - fr) * m;
	float px = max(fwidth(p.x), fwidth(p.y));
	float d = min(d2.x, d2.y);
	float auf = smoothstep(0.0015, 0.0030 + px, d);
	auf = mix(auf, 1.0 - 0.006 / min(m.x, m.y), clamp(px / (min(m.x, m.y) * 0.25), 0.0, 1.0));
	float w = wurf(z);
	vec3 c = mix(a, b, brett > 0.5 ? mod(z.x + z.y, 2.0) : w * w);
	c *= 0.93 + 0.14 * wurf(z + 7.3);
	float fase = (1.0 - smoothstep(0.002, 0.007, d)) * nah;
	n += (d2.x < d2.y ? vec2(fr.x < 0.5 ? -1.0 : 1.0, 0.0) : vec2(0.0, fr.y < 0.5 ? -1.0 : 1.0)) * fase * 0.55;
	n += (vec2(wurf(z + 1.7), wurf(z + 3.1)) - 0.5) * 0.030;
	return vec4(mix(f, c, auf), auf);
}

// Dielen oder Bretter längs u
vec3 bretter(vec2 p, vec2 m, vec3 a, vec3 b, inout vec2 n, out float spalt, float feld) {
	float zeile = floor(p.y / m.y);
	float x = p.x + wurf(vec2(zeile, 2.0)) * m.x;
	float brett = floor(x / m.x);
	float w = wurf(vec2(zeile, brett));
	vec2 fr = vec2(fract(x / m.x) * m.x, fract(p.y / m.y) * m.y);
	float d = min(min(fr.x, m.x - fr.x), min(fr.y, m.y - fr.y));
	float px = max(fwidth(p.x), fwidth(p.y));
	spalt = 1.0 - smoothstep(0.0008, 0.0022 + px, d) * (1.0 - clamp(px * 8.0, 0.0, 0.4));
	vec2 uv = vec2(x * 0.8 + w * 3.7, p.y * 0.8 + w * 9.1);
	vec3 t = textureGrad(oberflaechen, vec3(uv, feld), dFdx(p) * 0.8, dFdy(p) * 0.8).rgb / MITTEL;
	n.y += (w - 0.5) * 0.03;
	return mix(a, b, w) * t * (1.0 - 0.7 * spalt);
}

void fragment() {
	vec3 an = abs(v_n);
	bool liegt = an.y > 0.5;
	vec3 u_achse = liegt || an.z > 0.99 ? vec3(1.0, 0.0, 0.0) : normalize(vec3(-v_n.z, 0.0, v_n.x));      // an schiefen Wänden läuft das Muster mit
	vec3 v_achse = liegt ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec2 p = vec2(dot(v_ort, u_achse), dot(v_ort, v_achse));
	float nah = 1.0 - smoothstep(3.0, 9.0, -VERTEX.z);
	vec2 n = vec2(0.0);
	vec3 c = farbe1;
	float r = rau;
	float auf = 1.0;
	int was = art;
	vec2 m = mass;
	vec3 a = farbe1;
	vec3 b = farbe2;
	vec3 f = fuge;
	float re = reihe;
	float brett = schach;
	if (!liegt && sockel_art > 0 && v_ort.y < sockel_h) {
		was = sockel_art;
		m = sockel_mass;
		a = sockel1;
		b = sockel2;
		f = sockel_fuge;
		re = sockel_reihe;
		r = sockel_rau;
		brett = 0.0;
	}
	vec3 s = texture(spuren_bild, p / 1.1).rgb;
	float gross = texture(spuren_bild, p / 3.7 + 0.31).b;
	if (was == 1) {
		vec4 t = fliesen(p, m, re, a, b, f, brett, n, nah);
		c = t.rgb * (texture(oberflaechen, vec3(p * 1.3, 0.0)).rgb / MITTEL);
		auf = t.a;
		r = mix(0.95, r, auf);
	} else if (was == 2) {
		float spalt;
		vec2 q = liegt ? p : p.yx;
		vec2 nn = vec2(0.0);
		c = bretter(q, m, a, b, nn, spalt, 1.0);
		n += liegt ? nn : nn.yx;
		r = mix(r, 0.9, spalt);
	} else if (was == 3) {
		c = mix(a, b, gross * 0.6) * texture(oberflaechen, vec3(p * 0.9, 5.0)).rgb / MITTEL;
	} else if (was == 4) {
		vec4 t = fliesen(p, m, 0.0, a, b, f, 0.0, n, nah * 0.5);
		c = t.rgb * mix(1.0, texture(oberflaechen, vec3(p * 3.0, 15.0)).g / MITTEL, 0.35 * t.a);
		r = 0.95;
	} else {
		c = a * texture(putz, vec3(p * 0.55, 0.0)).rgb / 0.35;
		n += (texture(putz_relief, vec3(p * 0.55, 0.0)).rg * 2.0 - 1.0) * vec2(1.0, 1.0) * 0.6 * nah;
		c = mix(c, b * (dot(c, vec3(0.33)) / max(dot(a, vec3(0.33)), 0.01)), smoothstep(0.5, 1.0, gross) * 0.25);
	}

	// Gebrauch: Laufspur, dunkle Fugen, Kratzer, Wischer, unten an der Wand Spritzer und Schuhspuren
	float viel = spuren;
	if (liegt && v_ort.y < 1.0) {
		float laengs = max(abs(p.x - weg.x) - 0.28, max(weg.z - p.y, 0.0));
		float quer = max(abs(p.y - weg.z) - 0.30, 0.0);
		float gang = (1.0 - smoothstep(0.0, 0.55, min(laengs, quer))) * weg.w;
		float dreck = clamp(gang * (0.30 + 0.5 * s.b) + (1.0 - smoothstep(0.0, 0.5, gross)) * 0.35, 0.0, 1.0) * viel;
		c = mix(c, c * vec3(0.52, 0.45, 0.37), dreck * 0.75);
		r = mix(r, 0.62, clamp(gang * viel * 0.8 + s.g * viel * 0.6, 0.0, 1.0));
		c = mix(c, c * 1.25 + 0.03, s.r * viel * 0.35 * nah);
	} else if (!liegt) {
		float unten = 1.0 - smoothstep(0.0, 0.45, v_ort.y);
		float dreck = (unten * (0.25 + 0.6 * s.b) + smoothstep(0.7, 1.0, gross) * 0.10 + fett * smoothstep(0.5, 1.0, gross * 0.6 + s.b * 0.4) * 0.22) * viel;
		c = mix(c, c * vec3(0.58, 0.49, 0.38), clamp(dreck, 0.0, 0.8));
		r = mix(r, r < 0.4 ? 0.5 : r, clamp(s.g * viel, 0.0, 1.0));
		c = mix(c, c * 0.72, s.r * viel * 0.45 * unten);
	} else {
		c = mix(c, c * vec3(0.72, 0.62, 0.46), smoothstep(0.86, 1.0, gross) * viel * 0.55);        // Wasserfleck an der Decke
	}
	if (was == 1) {
		c = mix(c, c * vec3(0.6, 0.5, 0.4), (1.0 - auf) * viel * 0.7);
	}

	vec3 tu = (VIEW_MATRIX * MODEL_MATRIX * vec4(u_achse, 0.0)).xyz;
	vec3 tv = (VIEW_MATRIX * MODEL_MATRIX * vec4(v_achse, 0.0)).xyz;
	NORMAL = normalize(NORMAL + tu * n.x + tv * n.y);
	vec3 sp = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	float blank = 1.0 - smoothstep(0.05, 0.65, r);
	ALBEDO = c;
	EMISSION = raum_spiegel(normalize(sp)) * blank * (0.03 + 0.38 * fr);
	ROUGHNESS = max(r, 0.12);
	SPECULAR = mix(0.25, 0.6, blank);
}
