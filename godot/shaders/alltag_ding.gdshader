// Dinge, die Leute und Tiere bei sich haben (Auftrag 69 H, docs/alltag.md). Liest dieselben Ecken wie shop_model.gdshader (tools/shopkit.py),
// aber für draußen und für Bewegtes: Spuren liegen am Modell statt im Raum, kein gedachter Raum als Spiegelbild, Farbe je Stück als Instanzwert.
shader_type spatial;
render_mode cull_back;

const int OBERFLAECHEN = 16;
const float MITTEL = 0.5;

uniform sampler2DArray oberflaechen : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bilder : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform vec4 farbe : source_color = vec4(0.0);       // Alpha > 0,5: einfärbbare Teile in dieser Farbe (linear angekommen)
instance uniform float nass : hint_range(0.0, 1.0) = 0.0;

varying flat float v_art;
varying vec3 v_farbe;

vec3 aus_srgb(vec3 c) {
	c = clamp(c, 0.0, 1.0);
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	v_art = UV2.x;
	vec3 c = aus_srgb(COLOR.rgb);
	if ((int(UV2.x) & 128) != 0 && farbe.a > 0.5) {
		c = farbe.rgb * clamp(dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)) * 1.9, 0.35, 1.15);      // Verdeckung und Stoffteile bleiben sichtbar
	}
	v_farbe = c;
}

void fragment() {
	int art = int(v_art);
	int feld = art & 63;
	float metall = float((art >> 6) & 1);
	float rau = fract(v_art) / 0.98;
	float nah = 1.0 - smoothstep(4.0, 9.0, -VERTEX.z);
	vec3 c = v_farbe;
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	if (feld >= OBERFLAECHEN) {
		c *= textureGrad(bilder, vec3(UV, float(feld - OBERFLAECHEN)), ux, uy).rgb;
	} else {
		c *= textureGrad(oberflaechen, vec3(UV, float(feld)), ux, uy).rgb / MITTEL;
		if (nah > 0.0) {
			vec3 t = textureGrad(relief, vec3(UV, float(feld)), ux, uy).rgb;
			rau = clamp(rau * mix(1.0, t.b * 2.0, nah), 0.05, 1.0);
			vec3 px = dFdx(VERTEX);
			vec3 py = dFdy(VERTEX);
			vec3 a = cross(py, NORMAL);
			vec3 b = cross(NORMAL, px);
			vec3 tu = a * ux.x + b * uy.x;
			vec3 tv = a * ux.y + b * uy.y;
			float gross = max(dot(tu, tu), dot(tv, tv));
			if (gross > 1e-20 && gross < 1e20) {
				float s = inversesqrt(gross) * sign(dot(px, a) + 1e-30) * nah;
				NORMAL = normalize(NORMAL + tu * s * (t.r * 2.0 - 1.0) - tv * s * (t.g * 2.0 - 1.0));
			}
		}
	}
	ALBEDO = c * mix(1.0, 0.72, nass * (1.0 - metall));
	ROUGHNESS = mix(max(rau, 0.1), 0.22, nass * 0.7);
	METALLIC = metall * 0.55;
	SPECULAR = 0.45;
}
