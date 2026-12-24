// Wände, Böden und Decken der eigenen Wohnung und des Treppenhauses (HomeShell), in lokalen Metern des Hauses: Das Haus steht schräg zu den
// Weltachsen, darum wird mit der Lage der Ecke gerechnet. Ein Netz für alles: UV.x trägt das Muster, COLOR die Hauptfarbe, UV2.y die Höhe der Fliesen.
// Muster: 0 Putz, 1 Schachbrett (Kunststoffplatten, übereck), 2 Fischgrätparkett, 3 Wandfliesen bis UV2.y, darüber Putz, 4 Kunststein (Terrazzo),
// 5 Putz mit Sockel aus Ölfarbe bis UV2.y (an der Treppe läuft er schräg mit).
// UV2.x = Spuren (0 bis 1): abgelaufen, Kratzer, Wischer. Benutzt, aber geputzt.
shader_type spatial;
render_mode cull_back;

#include "shop_model.gdshaderinc"

uniform sampler2DArray oberflaechen : source_color, filter_linear_mipmap_anisotropic, repeat_enable;     // wie shop_model, Mittel 0,5
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray putz : source_color, filter_linear_mipmap_anisotropic, repeat_enable;             // assets/materials/farbe.jpg, Mittel 0,35
uniform sampler2DArray putz_relief : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_pos;
varying vec3 v_n;

void vertex() {
	v_pos = VERTEX;
	v_n = NORMAL;
}

float wurf(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

// Fuge: 1 auf der Platte, 0 in der Fuge. `n` bekommt die Fase und eine kaum sichtbare Schieflage jeder Platte.
float platte(vec2 p, float m, float breit, float px, float nah, inout vec2 n, out vec2 z) {
	vec2 q = p / m;
	z = floor(q);
	vec2 fr = fract(q);
	vec2 d2 = min(fr, 1.0 - fr) * m;
	float d = min(d2.x, d2.y);
	float fase = (1.0 - smoothstep(breit, breit + 0.004, d)) * nah;
	n += (d2.x < d2.y ? vec2(fr.x < 0.5 ? -1.0 : 1.0, 0.0) : vec2(0.0, fr.y < 0.5 ? -1.0 : 1.0)) * fase * 0.5;
	n += (vec2(wurf(z + 1.7), wurf(z + 3.1)) - 0.5) * 0.022;
	float auf = smoothstep(breit * 0.7, breit * 1.3 + px, d);
	return mix(auf, 1.0 - 4.0 * breit / m, clamp(px / (m * 0.25), 0.0, 1.0));
}

void fragment() {
	vec3 an = abs(v_n);
	bool liegt = an.y > 0.7;
	int muster = int(UV.x + 0.5);
	vec3 u_achse = liegt ? vec3(1.0, 0.0, 0.0) : (muster == 0 || muster == 5) ? (an.x > an.z ? vec3(0.0, 0.0, sign(v_n.x)) : vec3(-sign(v_n.z), 0.0, 0.0)) : normalize(vec3(-v_n.z, 0.0, v_n.x));      // runde Wände: kein Verziehen; auch auf der Schräge laufen die Muster gerade
	vec3 v_achse = liegt ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec2 p = vec2(dot(v_pos, u_achse), dot(v_pos, v_achse));
	// Ableitungen aus der Lage, nicht aus p: an der Kante zwischen zwei Achsen gäbe es sonst einen hellen Strich
	vec3 lx = dFdx(v_pos);
	vec3 ly = dFdy(v_pos);
	vec2 px2 = vec2(dot(lx, u_achse), dot(lx, v_achse));
	vec2 py2 = vec2(dot(ly, u_achse), dot(ly, v_achse));
	float px = max(length(px2), length(py2));
	float nah = 1.0 - smoothstep(3.0, 9.0, -VERTEX.z);
	float viel = UV2.x;
	vec3 farbe = aus_srgb(COLOR.rgb);
	vec3 c = farbe;
	float r = 0.85;
	vec2 n = vec2(0.0);
	vec3 s = textureGrad(spuren_bild, p / 1.1, px2 / 1.1, py2 / 1.1).rgb;
	float gross = textureGrad(spuren_bild, p / 3.7 + 0.31, px2 / 3.7, py2 / 3.7).b;

	if (muster == 3 && !liegt && p.y > UV2.y) {
		muster = 0;
	}
	bool oel = muster == 5 && !liegt && p.y < UV2.y;
	if (muster == 1 && liegt) {
		vec2 q = vec2(p.x + p.y, p.y - p.x) * 0.70711;
		vec2 z;
		vec2 nn = vec2(0.0);
		float auf = platte(q, 0.24, 0.0009, px, nah, nn, z);
		float dunkel = mod(z.x + z.y, 2.0);
		float w = wurf(z + 2.0);
		// jede Platte zeigt ein anderes Stück der Marmorierung
		vec2 uv = q * 1.6 + vec2(wurf(z + 5.0), wurf(z + 9.0)) * 4.0;
		vec3 ader = textureGrad(oberflaechen, vec3(uv, 4.0), dFdx(q) * 1.6, dFdy(q) * 1.6).rgb / MITTEL;
		c = mix(vec3(0.70, 0.68, 0.61), vec3(0.020, 0.020, 0.023), dunkel) * mix(vec3(1.0), ader, dunkel > 0.5 ? 0.9 : 0.55) * (0.92 + 0.12 * w);
		c = mix(vec3(0.10, 0.095, 0.085), c, auf);
		n += vec2(nn.x - nn.y, nn.x + nn.y) * 0.70711 * 0.5;
		r = mix(0.9, 0.30 + 0.06 * w, auf);
		c *= mix(1.0, 0.90, viel * smoothstep(0.45, 0.0, gross));
	} else if (muster == 2 && liegt) {
		// Fischgrätparkett, rotbraun gebeizt: Stäbe 7 x 42 cm. In Einheiten der Stabbreite liegt jeder Stab waagerecht oder senkrecht,
		// das Muster läuft als Treppe über das Raster; gedreht um 45°, damit die Spitzen durch den Raum zeigen.
		const float STAB = 0.070;
		const float LANG = 6.0;
		vec2 q = vec2(p.x + p.y, p.y - p.x) * 0.70711 / STAB;
		vec2 f = floor(q);
		float lage = mod(f.x - f.y, 2.0 * LANG);
		bool quer = lage < LANG;                                             // Stab läuft in q.x
		vec2 innen = quer ? vec2(lage + fract(q.x), fract(q.y)) : vec2(2.0 * LANG - 1.0 - lage + fract(q.y), fract(q.x));
		vec2 stab = quer ? vec2(f.x - lage, f.y) : vec2(f.x, f.y - (2.0 * LANG - 1.0 - lage)) + 0.37;
		float w = wurf(stab);
		vec2 d2 = min(innen, vec2(LANG, 1.0) - innen) * STAB;
		float d = min(d2.x, d2.y);
		vec2 uv = vec2(innen.x * STAB * 0.9 + w * 3.7, innen.y * STAB * 0.9 + wurf(stab + 4.0) * 9.1);
		vec2 gx = dFdx(p) * 0.9;
		vec2 gy = dFdy(p) * 0.9;
		vec3 t = textureGrad(oberflaechen, vec3(uv, 1.0), gx, gy).rgb / MITTEL;
		vec3 re = textureGrad(relief, vec3(uv, 1.0), gx, gy).rgb;
		c = farbe * mix(vec3(1.0), t, 0.7) * (0.74 + 0.46 * w) * mix(vec3(1.0), vec3(1.06, 0.97, 0.90), wurf(stab + 7.0));
		float spalt = 1.0 - smoothstep(0.0004, 0.0013 + px, d) * (1.0 - clamp(px * 14.0, 0.0, 0.45));
		c *= 1.0 - 0.62 * spalt;
		vec2 fase = (d2.x < d2.y ? vec2(innen.x < LANG * 0.5 ? -1.0 : 1.0, 0.0) : vec2(0.0, innen.y < 0.5 ? -1.0 : 1.0)) * (1.0 - smoothstep(0.0008, 0.0035, d)) * 0.28;
		vec2 m = ((re.rg * 2.0 - 1.0) * vec2(1.0, -1.0) * 0.35 + fase) * nah + (vec2(w, wurf(stab + 2.0)) - 0.5) * 0.02;
		m = quer ? m : m.yx;
		n += vec2(m.x - m.y, m.x + m.y) * 0.70711;
		r = mix(0.40 + 0.16 * (re.b - 0.5), 0.92, spalt);
		float gelaufen = smoothstep(0.35, 0.9, gross) * viel;
		c = mix(c, c * 1.15 + vec3(0.014, 0.010, 0.007), gelaufen * 0.6);
		r = mix(r, 0.60, gelaufen * 0.6);
	} else if (muster == 3) {
		vec2 z;
		float auf = platte(p, liegt ? 0.2 : 0.15, 0.0013, px, nah, n, z);
		c = farbe * (0.95 + 0.07 * wurf(z)) * mix(vec3(1.0), texture(oberflaechen, vec3(p * 1.1, 0.0)).rgb / MITTEL, 0.6);
		c = mix(vec3(0.36, 0.35, 0.33), c, auf);
		r = mix(0.92, liegt ? 0.34 : 0.14, auf);
	} else if (muster == 4) {
		c = farbe * texture(oberflaechen, vec3(p * 1.9, 5.0)).rgb / MITTEL;
		r = 0.36;
		if (liegt) {
			c = mix(c, c * 0.84, smoothstep(0.5, 1.0, gross) * viel);
		}
	} else {
		c = farbe * mix(vec3(1.0), textureGrad(putz, vec3(p * 0.55, 0.0), px2 * 0.55, py2 * 0.55).rgb / 0.35, 0.45);
		n += (textureGrad(putz_relief, vec3(p * 0.55, 0.0), px2 * 0.55, py2 * 0.55).rg * 2.0 - 1.0) * vec2(1.0, -1.0) * 0.45 * nah;
		c *= 0.97 + 0.05 * gross;
		r = 0.92;
		if (oel) {
			// etwas dunkler als die Wand, darunter an Boden und Stufen ein grauer Streifen (1,06 m unter der Oberkante)
			float streif = 1.0 - smoothstep(-px, px, p.y - (UV2.y - 1.06));
			c = mix(c * vec3(0.80, 0.785, 0.76), vec3(0.265, 0.250, 0.215), streif);
			r = 0.40 + 0.1 * s.g;
			n *= 0.7;
		}
	}

	// Gebrauch, sparsam: Kratzer am Boden, Streifen über der Fußleiste
	if (liegt) {
		c = mix(c, c * 1.22 + 0.02, s.r * viel * 0.30 * nah);
		r = mix(r, max(r, 0.55), s.g * viel * 0.45);
	} else {
		float unten = 1.0 - smoothstep(0.12, 0.55, v_pos.y);
		c *= 1.0 - viel * unten * (0.07 + 0.12 * s.b);
		c = mix(c, c * 0.78, s.r * viel * 0.25 * unten);
	}

	vec3 tu = (VIEW_MATRIX * MODEL_MATRIX * vec4(u_achse, 0.0)).xyz;
	vec3 tv = (VIEW_MATRIX * MODEL_MATRIX * vec4(v_achse, 0.0)).xyz;
	NORMAL = normalize(NORMAL + tu * n.x + tv * n.y);
	vec3 sp = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	float blank = 1.0 - smoothstep(0.05, 0.65, r);
	ALBEDO = c;
	EMISSION = raum_spiegel(normalize(sp)) * umgebung * blank * (0.02 + 0.30 * f);
	ROUGHNESS = max(r, 0.12);
	SPECULAR = mix(0.25, 0.55, blank);
}
