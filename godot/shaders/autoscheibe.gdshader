// Heile Autoscheiben (Auftrag 67, scripts/car_screen.gd): dunkles Glas wie bisher, dazu Regentropfen, Schmutzschleier und auf der Frontscheibe
// der Bogen, den die Wischer frei halten. Dieselbe Uhr treibt die Wischblätter in `autoplastik.gdshader`.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "nassglas.gdshaderinc"

varying vec3 v_teil;
varying vec3 v_lokal;
varying flat float v_schmutz;
varying flat float v_an;

void vertex() {
	v_teil = VERTEX;
	v_lokal = NORMAL;
	v_schmutz = schmutz;
	v_an = wischen;
	if (dot(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.rgb) > 0.0001) {
		float z = hash21(floor(MODEL_MATRIX[3].xz * 4.0));
		v_schmutz = 0.12 + 0.75 * z * z;
		v_an = 0.0;
	}
}

void fragment() {
	float film;
	float weiss;
	float schleier;
	vec3 kipp;
	nasse_scheibe(v_teil, normalize(v_lokal), -VERTEX.z, v_schmutz, v_an, TIME, film, weiss, schleier, kipp);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(kipp, 0.0)).xyz);
	ALBEDO = mix(w_farbe * COLOR.rgb, vec3(0.30, 0.28, 0.25), film) + vec3(weiss) * vec3(0.75, 0.82, 0.88);
	METALLIC = 0.2;
	SPECULAR = 0.9 * (1.0 - film);
	ROUGHNESS = clamp(0.06 + film * 0.6 + schleier * 1.2, 0.0, 1.0);
}
