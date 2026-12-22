// Glas der Bierflasche (Auftrag 58): eine einzige durchsichtige Lage. Das Bier darin ist gerechnet: ein waagerechter Spiegel in Weltlage,
// darunter dickes, leuchtendes Braun, darüber leeres Glas. Licht von hinten scheint durch (Himmel in Blickrichtung und BACKLIGHT).
shader_type spatial;
render_mode cull_back, depth_draw_never;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "gegenstand.gdshaderinc"

uniform vec4 glas : source_color = vec4(0.62, 0.36, 0.1, 1.0);
uniform vec4 bier : source_color = vec4(1.0, 0.90, 0.55, 1.0);
uniform float voll = 1.0;                                    // 0 = leer
uniform float beschlag = 0.35;                               // Tropfen vom Kühlschrank

varying float v_ueber;                                       // Höhe über dem Bierspiegel (m, in Weltlage)
varying float v_y;

void vertex() {
	vec3 achse = normalize(MODEL_MATRIX[1].xyz);
	vec3 mitte = (MODEL_MATRIX * vec4(0.0, 0.108, 0.0, 1.0)).xyz;
	v_ueber = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - mitte.y - mix(0.014, 0.094, abs(achse.y));
	v_y = VERTEX.y;
}

void fragment() {
	vec3 nah = normalize(NORMAL);
	float dick = 1.0 - clamp(dot(nah, VIEW), 0.0, 1.0);        // am Rand schaut man durch viel Glas
	vec3 finger = texture(farbe, vec3(UV, float(G_FINGER))).rgb;
	vec2 kipp = texture(flaeche, vec3(UV, float(G_FINGER))).rg * 2.0 - 1.0;
	float perle = smoothstep(0.05, 0.4, finger.g) * max(beschlag, naesse) * (1.0 - smoothstep(0.25, 0.55, dick));      // am Rand würden Tropfen flimmern
	vec3 n = mat_kippen(nah, VERTEX, UV, kipp * perle);
	NORMAL = n;
	float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
	float drin = voll * (1.0 - smoothstep(-0.0006, 0.0006, v_ueber));
	float schaum = voll * (1.0 - smoothstep(0.0, 0.0035, abs(v_ueber - 0.001))) * 0.8;
	float blase = drin * smoothstep(0.90, 0.94, vnoise(vec2(UV.x * 60.0, UV.y * 38.0 - TIME * 0.6))) * 0.5;

	vec3 durch = pow(max(glas.rgb, vec3(0.001)), vec3(0.78 + dick * 1.3));      // Farbe, die das Glas durchlässt: am Rand satter und dunkler
	durch *= mix(vec3(1.0), bier.rgb, drin);
	// Was dahinter hell ist: Himmel in Blickrichtung, im Zylinder seitenverkehrt gebrochen
	vec3 hin = normalize((INV_VIEW_MATRIX * vec4(refract(-VIEW, n, 0.75), 0.0)).xyz);
	vec3 licht = umgebung_weich(hin) + umgebung_weich(vec3(hin.x, abs(hin.y) + 0.35, hin.z)) * 0.5;
	vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
	float fr = schlick(0.05, ndv);
	vec3 spiegel = umgebung(r, 0.05 + finger.r * 0.4) * fr;

	ALBEDO = durch * 0.22 + vec3(0.9, 0.82, 0.62) * schaum * 0.6 + vec3(0.25, 0.22, 0.18) * finger.r * 0.12;
	BACKLIGHT = durch * 0.5;
	ROUGHNESS = 0.06 + finger.r * 0.35;
	SPECULAR = 0.55;
	EMISSION = durch * licht * mix(0.42, 0.62, drin) * (1.0 - dick * 0.7) + spiegel + durch * blase * licht;
	float a = mix(0.62, 0.90, drin);
	a = mix(a, 0.97, pow(dick, 1.6));
	ALPHA = clamp(max(a, schaum) + dot(spiegel, vec3(0.5)) + perle * 0.12, 0.0, 1.0);
}
