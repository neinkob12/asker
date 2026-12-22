// Gegenstände mit echten Rundungen (Auftrag 59): nimmt die Normalen des Modells (weich, mit harten Kanten, wo sie hingehören) statt der
// Bildschirm-Ableitung aus flat.gdshader. Dazu Abrieb an den Kanten, Staub am Boden und eine leise Fleckigkeit, alles gerechnet.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float use_vertex_color = 1.0;
uniform float dirt : hint_range(0.0, 1.0) = 0.5;
uniform float stoff = -1.0;                // Feld der Materialkarte wie in flat.gdshader, -1 = keins
uniform float stoff_size = 1.5;
uniform float upright = 0.0;               // 1 = Maserung senkrecht bzw. längs z
uniform float grain = 0.0;                 // 1 = Holz: Maserung längs der langen Achse (nur, wo keine Karte liegt)

#include "common.gdshaderinc"
#include "material.gdshaderinc"

varying vec3 v_obj;
varying vec3 v_nrm;
varying vec3 v_world;

void vertex() {
	v_obj = VERTEX;
	v_nrm = NORMAL;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL + vec3(0.0, 0.0, 1e-9));
	NORMAL = dot(n, VIEW) < -0.35 ? -n : n;          // nur echte Rückseiten drehen, am Umriss darf die Normale leicht wegzeigen
	vec3 c = albedo.rgb;
	if (use_vertex_color > 0.5) {
		c *= COLOR.rgb;
	}
	vec3 on = abs(v_nrm);
	vec2 q = on.y > 0.6 ? v_obj.xz : (on.x > on.z ? v_obj.zy : v_obj.xy);
	if (upright > 0.5) {
		q = q.yx;
	}
	float rough = roughness;
	float probe = stoff > -0.5 ? probe_maske(v_world.xz) : 0.0;
	float near = 1.0 - smoothstep(6.0, 22.0, -VERTEX.z);       // Feinheiten nur aus der Nähe, sonst flimmern sie
	if (near > 0.0) {
		if (grain > 0.5 && probe < 0.5) {
			float w = vnoise(vec2(q.x * 3.0, q.y * 90.0)) * 0.6 + vnoise(vec2(q.x * 9.0 + 7.0, q.y * 220.0)) * 0.4;
			c *= mix(1.0, 0.72 + 0.5 * w, near);
			rough += (w - 0.5) * 0.15 * near;
		}
		float spots = vnoise(q * 14.0 + v_world.xz * 0.37) * 0.6 + vnoise(q * 43.0) * 0.4;
		c *= mix(1.0, 0.90 + 0.18 * spots, near * dirt);
		rough = clamp(rough + (spots - 0.5) * 0.28 * near * dirt, 0.05, 1.0);
	}
	// Staub und Spritzwasser am Boden, Staub auf waagerechten Flächen
	float low = (1.0 - smoothstep(0.02, 0.32, v_obj.y)) * (0.45 + 0.55 * vnoise(v_world.xz * 7.0 + v_obj.y * 9.0));
	float top = smoothstep(0.75, 1.0, v_nrm.y) * 0.18;
	c = mix(c, vec3(0.105, 0.095, 0.08), clamp(low * 0.6 + top, 0.0, 1.0) * dirt * 0.75);
	rough = mix(rough, 0.92, clamp(low * 0.7 + top, 0.0, 1.0) * dirt);
	if (probe > 0.002) {
		vec3 k = mat_farbe(vec2(q.x, -q.y) / stoff_size, stoff);
		vec3 s = mat_flaeche(vec2(q.x, -q.y) / stoff_size, stoff);
		c *= mix(vec3(1.0), k, probe);
		rough = mix(rough, s.z, probe);
		if (probe_guete > 1) {
			NORMAL = mat_kippen(NORMAL, VERTEX, q, s.xy * probe);
		}
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = metallic;
	SPECULAR = 0.42;
}
