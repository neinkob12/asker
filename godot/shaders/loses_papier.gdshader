// Lose Blätter (Auftrag 69, scripts/loses/papers.gd): ein Gitter je Bogen, gebogen und flatternd im Vertex-Shader.
//   INSTANCE_CUSTOM = (Zelle vorn, Biegung −1..1, Flattern 0..1, Nässe 0..1)      COLOR = (Zufall, Zelle hinten / 32, liegt 0/1, Steifheit)
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

#include "common.gdshaderinc"

uniform sampler2D bogen : source_color, filter_linear_mipmap_anisotropic;
global uniform vec3 wind;

varying flat vec4 v_c;
varying flat vec4 v_i;
varying vec2 v_p;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	v_i = COLOR;
	float zufall = v_i.r;
	float liegt = v_i.b;
	float weich = 1.0 - v_i.a;
	vec2 p = VERTEX.xz;                              // −0,5 … 0,5
	v_p = p + 0.5;
	float gr = length(MODEL_MATRIX[2].xyz);          // Höhe des Bogens in m: Auslenkung bleibt im Maß
	float a = zufall * 6.2832;
	vec2 quer = vec2(cos(a), sin(a));
	float s = dot(p, quer);
	float trocken = 1.0 - 0.9 * v_c.a;
	// Grundbiegung: liegend heben sich die Ecken, fliegend rollt sich das Blatt
	float ecken = max(abs(p.x), abs(p.y)) * 2.0;
	float y = v_c.g * (s * s * 1.7 - 0.12) * (0.35 + 0.65 * weich);
	y += liegt * trocken * 0.16 * pow(ecken, 3.0) * (0.35 + 0.65 * fract(zufall * 7.3)) * step(0.35, fract(zufall * 3.7 + p.x * 0.5 + p.y * 0.8));
	// Flattern: eine Welle läuft über das Blatt, im Wind zittert auch die lose Ecke eines liegenden
	float amp = v_c.b * (0.10 + 0.20 * weich) * trocken;
	float lose = liegt * trocken * smoothstep(0.10, 0.75, wind.z) * 0.22 * max(0.0, s + 0.1) * (0.4 + weich);
	float t = TIME * (17.0 + 9.0 * fract(zufall * 5.1));
	y += (amp + lose) * sin(t - s * 7.0 + zufall * 40.0) * (0.35 + abs(s) * 1.3);
	y += lose * 0.9;
	VERTEX.y = max(y, liegt > 0.5 ? 0.0 : -9.0) * gr;
	// Neigung aus den gleichen Formeln genügt genähert über die Welle
	float dy = v_c.g * 3.4 * s * (0.35 + 0.65 * weich) - (amp + lose) * 7.0 * cos(t - s * 7.0 + zufall * 40.0) * (0.35 + abs(s) * 1.3);
	NORMAL = normalize(vec3(-dy * quer.x, 1.0, -dy * quer.y));
	// Maßstab der Instanz steckt nur in x und z
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX.x, VERTEX.y, VERTEX.z, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(v.xyz * (1.0 - 0.0035 * liegt), 1.0);      // liegend ein Hauch vor dem Boden
}

void fragment() {
	vec3 c = cross(dFdx(VERTEX), dFdy(VERTEX)) * 1000.0;
	float len2 = dot(c, c);
	vec3 flach = len2 > 1e-16 && len2 < 1e16 ? c / sqrt(len2) : VIEW;
	flach = dot(flach, VIEW) < 0.0 ? -flach : flach;
	bool hinten = dot(NORMAL, VIEW) < 0.0;
	vec3 n = hinten ? -NORMAL : NORMAL;
	NORMAL = normalize(mix(flach, n, step(0.2, dot(n, flach))));
	float zelle = floor((hinten ? v_i.g * 32.0 : v_c.r) + 0.5);
	vec2 q = clamp(v_p, 0.012, 0.988);
	if (hinten) {
		q.x = 1.0 - q.x;
	}
	vec2 uv = (vec2(mod(zelle, 8.0), floor(zelle / 8.0)) + q) / vec2(8.0, 4.0);
	vec4 bild = textureGrad(bogen, uv, dFdx(v_p) / vec2(8.0, 4.0), dFdy(v_p) / vec2(8.0, 4.0));
	if (bild.a < 0.45) {
		discard;
	}
	// Knitterfalten: helle Kanten und schmutzige Mulden, je Blatt anders
	float z = v_i.r * 91.0;
	vec2 k = v_p * 5.0 + z;
	float f1 = abs(vnoise(k) - 0.5);
	float f2 = abs(vnoise(k * 2.3 + 17.0) - 0.5);
	float falte = 1.0 - smoothstep(0.0, 0.05, min(f1, f2 * 1.4));
	float schmutz = smoothstep(0.45, 0.85, vnoise(v_p * 3.0 + z * 1.7)) * (0.35 + 0.5 * fract(z));
	vec3 farbe = bild.rgb * mix(vec3(1.0), vec3(0.62, 0.58, 0.52), schmutz * 0.7);
	farbe *= 1.0 - falte * 0.13 * (1.0 - v_i.a * 0.6);
	farbe *= 0.86;
	ALBEDO = farbe * mix(1.0, 0.58, v_c.a);
	ROUGHNESS = mix(0.88, 0.32, v_c.a);
	SPECULAR = mix(0.25, 0.5, v_c.a);
	BACKLIGHT = farbe * 0.22 * (1.0 - v_c.a);
}
