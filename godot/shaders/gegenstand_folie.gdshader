// Folie des Warentütchens (Auftrag 58): eine durchsichtige Lage mit harten Knitterfalten, die im Licht aufblitzen. Man sieht die Ware dahinter.
shader_type spatial;
render_mode cull_back, depth_draw_never;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "gegenstand.gdshaderinc"

void fragment() {
	vec2 uv = UV * 0.62;
	vec3 t = texture(farbe, vec3(uv, float(G_FOLIE))).rgb;         // R Knick, G feine Falten, B Zelle
	float kante = smoothstep(0.93, 1.0, UV2.y);
	if (probe_guete == 0) {
		ALBEDO = vec3(0.8, 0.83, 0.84);
		ALPHA = 0.22;
		ROUGHNESS = 0.4;
	} else {
		vec2 kipp = texture(flaeche, vec3(uv, float(G_FOLIE))).rg * 2.0 - 1.0;
		vec3 n = mat_kippen(normalize(NORMAL), VERTEX, uv, kipp * 1.7);
		NORMAL = n;
		float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
		vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
		vec3 spiegel = umgebung(r, 0.12);
		float glanz = schlick(0.07, ndv);
		float perle = smoothstep(0.05, 0.4, texture(farbe, vec3(UV * 1.3, float(G_FINGER))).g) * naesse;
		float hell = dot(probe_horizont, vec3(0.3, 0.5, 0.2)) + 0.06 * probe_nacht;
		EMISSION = spiegel * (glanz * 0.9 + t.r * 0.10) + vec3(hell) * perle * 0.12;
		ALBEDO = vec3(0.86, 0.89, 0.9);
		ROUGHNESS = 0.16;
		SPECULAR = 0.6;
		ALPHA = clamp(0.07 + t.r * 0.14 + glanz * 0.55 + perle * 0.15 + kante * 0.2, 0.0, 0.85);
	}
}
