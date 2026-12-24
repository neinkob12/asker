// Heile Autoscheiben (Auftrag 67, scripts/car_screen.gd): dunkles Glas wie bisher, dazu Regentropfen, Schmutzschleier und auf der Frontscheibe
// der Bogen, den die Wischer frei halten. Dieselbe Uhr treibt die Wischblätter in `autoplastik.gdshader`.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "nassglas.gdshaderinc"
#include "platz.gdshaderinc"
#include "platz/lack.gdshaderinc"
#include "platz/innenraum.gdshaderinc"

varying vec3 v_teil;
varying vec3 v_lokal;
varying flat float v_schmutz;
varying flat float v_an;
varying vec3 v_auge;
varying flat float v_wer;

void vertex() {
	v_teil = VERTEX;
	v_lokal = NORMAL;
	v_schmutz = schmutz;
	v_an = wischen;
	v_auge = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	v_wer = hash21(floor(MODEL_MATRIX[3].xz * 3.0));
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
	if (platz_an > 0.5 && cab_da > 0.5) {
		// Getöntes Glas: dahinter der gerechnete Innenraum, davor die Spiegelung (flach gesehen stark, senkrecht kaum)
		vec3 rd = normalize(v_teil - v_auge);
		vec3 sonne = vec3(0.0);
		vec3 c = platz_innen(v_teil + rd * 0.004, rd, v_wer, length(fwidth(v_teil)));
		vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
		float f = schlick(0.045, abs(dot(NORMAL, VIEW)));
		float hell = dot(probe_horizont, vec3(0.3, 0.5, 0.2)) + 0.4 * dot(probe_zenit, vec3(0.3, 0.5, 0.2));
		float heck = smoothstep(0.35, 0.9, v_lokal.z) + step(rear.y - 0.45, v_teil.z) * step(0.5, abs(v_lokal.x));      // hinten dunkler getönt
		vec3 toenung = mix(vec3(0.50, 0.56, 0.55), vec3(0.20, 0.225, 0.225), clamp(heck, 0.0, 1.0));
		ALBEDO = vec3(0.012, 0.014, 0.014) + vec3(0.30, 0.28, 0.25) * film * 0.55 + vec3(weiss) * vec3(0.75, 0.82, 0.88);
		EMISSION = (c * toenung * hell * 0.62 * (1.0 - film) + auto_spiegel(r, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 0.0) * min(f * 2.6 + 0.09, 1.0) * (1.0 - film) + sonne);
		METALLIC = 0.0;
		SPECULAR = 0.5 * (1.0 - film);
		ROUGHNESS = clamp(0.025 + film * 0.6 + schleier * 1.2, 0.0, 1.0);
	}
}
