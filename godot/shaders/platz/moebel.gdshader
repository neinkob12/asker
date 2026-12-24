// Neue Auslagen, Tische, Stühle und Dinge an Wänden (Auftrag 68, tools/platz/build_moebel.py)
//   COLOR = Farbton (sRGB) über der Karte, bei MultiMesh mal Ton des Stücks   UV = Lage im Feld   UV2 = Feld, durchsichtiger Rand (1)
shader_type spatial;
render_mode cull_back;

#include "../common.gdshaderinc"
#include "../material.gdshaderinc"

uniform sampler2DArray farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray flaeche : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetter_nass;

varying flat vec2 v_art;
varying vec3 v_ton;
varying vec3 v_ort;
varying float v_hoch;

void vertex() {
	v_art = COLOR.a < 0.9 ? vec2(floor(COLOR.a * 255.0 / 8.0), 0.0) : UV2;      // `fest_*`: Feld im Alpha, damit es Bruchstücke behalten
	v_ton = pow(COLOR.rgb, vec3(2.2));
	v_ort = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_hoch = VERTEX.y;
}

void fragment() {
	float feld = floor(v_art.x + 0.5);
	vec4 c = texture(farbe, vec3(UV, feld));
	vec4 s = texture(flaeche, vec3(UV, feld));
	if (v_art.y > 0.5) {
		// in der Ferne mitteln sich dünne Blätter weg: Schwelle mit der Mipstufe senken
		vec2 t = fwidth(UV) * 1024.0;
		if (c.a * (1.0 + 0.35 * max(log2(max(max(t.x, t.y), 1.0)), 0.0)) < 0.5) {
			discard;
		}
	}
	vec3 a = c.rgb * v_ton;
	float rau = s.z;
	vec3 n0 = NORMAL;
	if (v_art.y < 0.5 && feld != 1.0) {
		NORMAL = mat_kippen(NORMAL, VERTEX, UV, (s.xy * 2.0 - 1.0) * 0.8);
	}
	vec3 nw = (INV_VIEW_MATRIX * vec4(n0, 0.0)).xyz;
	vec2 q = vec2(v_ort.x + v_ort.z, v_ort.y);
	// Straßendreck unten, Staub oben, kleine Unterschiede
	float dreck = exp(-max(v_hoch, 0.0) * 9.0) * (0.35 + 0.65 * vnoise(q * 11.0));
	a = mix(a, vec3(0.075, 0.066, 0.055), dreck * 0.55);
	a *= 0.9 + 0.18 * vnoise(q * 5.0 + 3.0);
	a = mix(a, vec3(0.19, 0.175, 0.155), 0.12 * smoothstep(0.7, 1.0, nw.y));
	rau = mix(rau, 0.9, dreck * 0.5);
	float nass = wetter_nass * smoothstep(-0.1, 0.7, nw.y + 0.35);
	a *= 1.0 - 0.3 * nass;
	rau = mix(rau, 0.14, nass * 0.7);
	ALBEDO = a * min(1.0, 0.62 / max(max(a.r, max(a.g, a.b)), 0.001));
	ROUGHNESS = clamp(rau, 0.05, 1.0);
	METALLIC = s.w;
	SPECULAR = 0.4;
}
