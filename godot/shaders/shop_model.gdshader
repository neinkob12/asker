// Feste Teile aller Ladenmodelle: ein Material je Quelle (Klasse ShopModels, docs/laeden-innen.md).
shader_type spatial;
render_mode cull_back;

#include "shop_model.gdshaderinc"

uniform sampler2DArray oberflaechen : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable;       // R, G Normale, B Rauheit
uniform sampler2DArray bilder : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float drehen = 0.0;                // Umdrehungen je Sekunde um die eigene Hochachse (Drehspieß)
uniform float helligkeit = 1.0;            // Leuchten und Spiegelung zusammen
instance uniform float flackern = 0.0;     // 1 = Leuchtendes geht unruhig an und aus (kaputte Röhre)

varying flat float v_art;
varying float v_kante;
varying vec3 v_farbe;
varying vec3 v_ort;
varying vec3 v_wand;

void vertex() {
	v_art = UV2.x;
	v_kante = UV2.y;
	vec3 c = COLOR.rgb;
	if ((int(UV2.x) & 128) != 0 && INSTANCE_CUSTOM.a > 0.5) {
		c = INSTANCE_CUSTOM.rgb * (0.299 * c.r + 0.587 * c.g + 0.114 * c.b);     // Ersatzfarbe ist hell: Verdeckung bleibt drin
	}
	v_farbe = c;
	v_ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wand = mat3(MODEL_MATRIX) * NORMAL;
	if (drehen != 0.0) {
		float a = TIME * drehen * TAU;
		mat2 m = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		VERTEX.xz = m * VERTEX.xz;
		NORMAL.xz = m * NORMAL.xz;
	}
}

void fragment() {
	int art = int(v_art);
	int feld = art & 63;
	float metall = float((art >> 6) & 1);
	float abnutzung = float((art >> 8) & 3) / 3.0;
	float fett = float((art >> 10) & 3) / 3.0;
	float rau = fract(v_art) / 0.98;
	float leuchten = COLOR.a * 4.0;
	float nah = 1.0 - smoothstep(4.0, 10.0, -VERTEX.z);
	vec3 c = aus_srgb(v_farbe);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);

	if (feld >= OBERFLAECHEN) {
		c *= textureGrad(bilder, vec3(UV, float(feld - OBERFLAECHEN)), ux, uy).rgb;
	} else {
		c *= textureGrad(oberflaechen, vec3(UV, float(feld)), ux, uy).rgb / MITTEL;
		if (nah > 0.0) {
			vec3 t = textureGrad(relief, vec3(UV, float(feld)), ux, uy).rgb;
			rau = clamp(rau * mix(1.0, t.b * 2.0, nah), 0.04, 1.0);
			// Achsen der Oberfläche aus den Ableitungen: Die Modelle bringen keine Tangenten mit
			vec3 px = dFdx(VERTEX);
			vec3 py = dFdy(VERTEX);
			vec3 a = cross(py, NORMAL);
			vec3 b = cross(NORMAL, px);
			vec3 tu = a * ux.x + b * uy.x;
			vec3 tv = a * ux.y + b * uy.y;
			float gross = max(dot(tu, tu), dot(tv, tv));
			if (gross > 1e-20 && gross < 1e20) {
				float s = inversesqrt(gross) * sign(dot(px, a) + 1e-30) * nah;
				vec3 n = NORMAL + tu * s * (t.r * 2.0 - 1.0) - tv * s * (t.g * 2.0 - 1.0);
				NORMAL = normalize(n);
			}
		}
	}

	if (nah > 0.0 && leuchten < 0.1) {
		vec3 s = spuren_an(v_ort, v_wand, 0.9);
		float viel = spuren * (0.35 + abnutzung);
		bool holz = feld == 1 || feld == 2 || feld == 9 || feld == 12;
		// Kratzer: in Lack und Holz hell, in Metall blank
		float kratz = s.r * clamp(viel, 0.0, 1.0) * nah;
		c = mix(c, c * 1.25 + (metall > 0.5 ? 0.05 : 0.09), kratz * (feld >= OBERFLAECHEN ? 0.35 : (feld == 14 ? 0.25 : 0.65)));
		rau = mix(rau, metall > 0.5 ? 0.6 : 0.8, kratz * 0.7);
		// Freie Kanten: Lack platzt ab, Holz wird hell, Metall blank
		float kante = v_kante * smoothstep(0.0, 0.10, clamp(viel, 0.0, 1.0) * 0.85 - s.b) * nah;
		vec3 unten = metall > 0.5 ? c * 1.6 + 0.10 : (holz ? c * 1.5 + vec3(0.07, 0.05, 0.03) : c * 1.35 + 0.07);
		bool durch = feld == 14 && metall < 0.5;              // Kunststoff ist durchgefärbt: Kanten werden nur speckig
		c = mix(c, min(unten, vec3(0.85)), kante * (durch ? 0.12 : 0.8));
		rau = mix(rau, metall > 0.5 ? 0.12 : (durch ? 0.25 : 0.7), kante);
		// Finger, Wischer, Ringe: Glattes wird stumpf, Mattes speckig
		float finger = s.g * spuren * (0.30 + fett) * nah;
		rau = mix(rau, rau < 0.45 ? 0.55 : 0.3, clamp(finger, 0.0, 1.0) * 0.8);
		c *= 1.0 - 0.16 * clamp(finger, 0.0, 1.0);
		// Schmutz und Fett: große Flecken, wo das Modell es vorsieht
		float fein = fett > 0.1 ? spuren_an(v_ort, v_wand, 0.31).b : s.b;
		float dreck = smoothstep(0.62, 0.0, s.b * 0.6 + fein * 0.4) * spuren * (0.07 + fett * 0.36) * nah;
		c = mix(c, c * vec3(0.55, 0.43, 0.29), clamp(dreck, 0.0, 0.85));
		rau = mix(rau, 0.35, clamp(dreck, 0.0, 1.0) * fett * 0.8);
	}

	if (flackern > 0.0) {
		float z = floor(TIME * 14.0);
		float w = fract(sin(z * 12.9898 + v_ort.x) * 43758.5453);
		leuchten *= mix(1.0, step(0.35, w) * (0.55 + 0.45 * w), step(0.45, fract(TIME * 0.17 + v_ort.z)) * flackern);
	}

	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	vec3 env = raum_spiegel(normalize(r)) * helligkeit * umgebung;
	float blank = 1.0 - smoothstep(0.05, 0.6, rau);
	ALBEDO = c * mix(1.0, 0.45, metall);
	EMISSION = c * leuchten * helligkeit;
	EMISSION += metall * c * mix(vec3(0.30) * umgebung, env, blank * 0.75 + 0.15) * 0.5;
	EMISSION += (1.0 - metall) * env * blank * (0.035 + 0.45 * f);
	ROUGHNESS = max(rau, 0.08);
	METALLIC = metall * 0.35;                // der Rest der Spiegelung ist oben gerechnet: ohne Umgebungsbild wäre Metall schwarz
	SPECULAR = mix(0.35, 0.7, blank);
}
