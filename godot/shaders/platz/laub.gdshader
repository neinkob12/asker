// Laub der neuen Bäume (Auftrag 68): Karten mit Zweigbildern. Die Normale zeigt weich von der Krone weg (runde Krone), das Relief der Blätter
// kommt aus der Normalkarte in der Ebene der Karte. Gegen die Sonne leuchten die Blätter durch (BACKLIGHT).
// COLOR: R Verdeckung (0 innen), G Zufall je Karte, B Phase im Wind, A wie frei die Ecke flattert.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;

uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 ton : source_color = vec3(1.0);
uniform float relief_staerke = 0.8;
uniform float durchlicht = 0.55;
uniform float bogen = 2048.0;             // Kantenlänge des Bogens (für weiche Kanten)
global uniform vec3 wind;
global uniform float wetter_nass;

varying vec3 v_soft;
varying flat vec2 v_card;

#include "stufe.gdshaderinc"
varying flat vec3 v_fuss;

void vertex() {
	v_fuss = MODEL_MATRIX[3].xyz;
	v_soft = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	v_card = COLOR.gb;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mat3 zurueck = transpose(mat3(MODEL_MATRIX));
	float s = 1.0 / max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.01);
	float hoch = smoothstep(2.0, 14.0, VERTEX.y);
	float boe = 0.25 + wind.z * (0.6 + 0.6 * sin(TIME * 0.55 - dot(w.xz, wind.xy) * 0.09) * sin(TIME * 0.31 + w.x * 0.05));
	float schwung = sin(TIME * 1.15 + w.x * 0.35 + w.z * 0.27) * 0.6 + sin(TIME * 2.1 + COLOR.b * 6.28) * 0.4;
	vec3 zug = vec3(wind.x, 0.0, wind.y) * boe * (0.10 + 0.05 * schwung) * hoch;
	float zittern = sin(TIME * (4.2 + COLOR.b * 2.6) + COLOR.g * 40.0 + UV.x * 9.0) * COLOR.a * (0.012 + 0.035 * boe);
	zug += NORMAL * zittern + vec3(0.0, schwung * 0.03 * COLOR.a * boe, 0.0);
	VERTEX += zurueck * zug * s;
}

void fragment() {
	if (!IN_SHADOW_PASS && stufe_weg(FRAGCOORD.xy, v_fuss, CAMERA_POSITION_WORLD)) {
		discard;
	}
	vec4 t = texture(farbe, UV);
	vec3 soft = normalize(v_soft + vec3(0.0, 0.0, 1e-6));
	// Ebene der Karte aus den Ableitungen: Lage der Normalkarte ohne gespeicherte Tangenten
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	vec3 tu = normalize(dx * uy.y - dy * ux.y + vec3(1e-9));
	vec3 tv = normalize(dy * ux.x - dx * uy.x + vec3(1e-9));
	float dreh = sign(ux.x * uy.y - ux.y * uy.x);
	vec3 karte = normalize(cross(dx, dy) + vec3(0.0, 0.0, 1e-9));
	karte *= sign(dot(karte, VIEW));
	vec3 r = texture(relief, UV).xyz * 2.0 - 1.0;
	vec3 blatt = normalize(tu * r.x * dreh - tv * r.y * dreh + karte * max(r.z, 0.15));
	float nah = 1.0 - 0.5 * smoothstep(20.0, 70.0, -VERTEX.z);
	vec3 n = normalize(soft + blatt * relief_staerke * nah);
	float zu = dot(n, VIEW);
	n = zu < 0.03 ? normalize(n + VIEW * (0.03 - zu)) : n;
	NORMAL = n;
	float innen = COLOR.r;
	vec3 c = t.rgb * ton;
	c *= mix(vec3(0.86, 0.94, 0.90), vec3(1.16, 1.06, 0.92), v_card.x);
	c *= mix(0.42, 1.0, smoothstep(0.0, 0.7, innen));
	ALBEDO = c;
	AO = mix(0.25, 1.0, innen);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(0.52, 0.30, wetter_nass);
	SPECULAR = 0.35 * innen;
	BACKLIGHT = c * vec3(1.05, 1.15, 0.45) * durchlicht * mix(0.35, 1.0, innen);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.35;
	ALPHA_TEXTURE_COORDINATE = UV * bogen;
}
