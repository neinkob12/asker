// Scheiben der Türen, Schaufenster und Fenster aus dem Fassadenbaukasten (Auftrag 57): dunkel, mit Spiegelbild der Straße.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Normale zur Kamera ausrichten (Begründung in flat.gdshader)
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	ALBEDO = vec3(0.03, 0.04, 0.05);
	float probe = probe_maske(v_world.xz);
	ROUGHNESS = mix(0.9, 0.12, probe);
	SPECULAR = mix(0.2, 0.3, probe);
	if (probe > 0.002) {
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		r += vec3(vnoise(v_world.xy * 1.1) - 0.5, vnoise(v_world.zy + 7.0) - 0.5, vnoise(v_world.xz + v_world.y) - 0.5) * 0.05;
		EMISSION = stadt_spiegel(normalize(r)) * schlick(0.09, dot(NORMAL, VIEW)) * probe;
	}
}
