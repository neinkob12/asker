// Autolack: Farbe je Auto (Uniform) oder je Instanz (MultiMesh, INSTANCE_CUSTOM.rgb), Verdeckung kommt aus der Vertex-Farbe.
shader_type spatial;
render_mode cull_back;

uniform vec3 tint : source_color = vec3(0.5, 0.5, 0.5);
varying vec3 v_tint;
varying vec3 v_world;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

void vertex() {
	v_tint = tint;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (dot(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.rgb) > 0.0001) {
		v_tint = INSTANCE_CUSTOM.rgb;
	}
}

void fragment() {
	// Normale zur Kamera ausrichten (Begründung in flat.gdshader)
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	ALBEDO = v_tint * COLOR.rgb;
	METALLIC = 0.25;
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
	CLEARCOAT = 0.4;
	CLEARCOAT_ROUGHNESS = 0.08;
	float probe = probe_maske(v_world.xz);
	if (probe > 0.002) {
		// Klarlack: Himmel und Häuserzeile spiegeln sich, flach gesehen stärker; Straßenstaub an den Schwellern
		vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
		float f = schlick(0.06, dot(NORMAL, VIEW));
		EMISSION = stadt_spiegel(r) * f * 0.9 * probe * COLOR.r;
		float staub = (1.0 - smoothstep(0.2, 0.75, v_world.y)) * (0.35 + 0.5 * vnoise(v_world.xz * 3.0 + v_world.y * 5.0));
		ALBEDO = mix(ALBEDO, vec3(0.16, 0.145, 0.125), staub * 0.55 * probe);
		METALLIC = mix(0.25, 0.4 * (1.0 - staub), probe);
		ROUGHNESS = mix(0.3, mix(0.28, 0.75, staub), probe);
		CLEARCOAT = mix(0.4, 0.8 * (1.0 - staub), probe);
	}
}
