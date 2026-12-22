// Flächig geschattetes Low Poly: Normale je Dreieck aus den Bildschirmableitungen, matte Farbe.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.9;
uniform float use_vertex_color = 1.0;
// Grafikprobe (Auftrag 57): Feld der Materialkarte (M_* in material.gdshaderinc), -1 = glatte Farbe; Größe in Metern
uniform float stoff = -1.0;
uniform float stoff_size = 1.5;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

varying vec3 v_obj;
varying vec3 v_world;

void vertex() {
	v_obj = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Die sichtbare Seite zeigt immer zur Kamera. Das Vorzeichen der Ableitungen hängt vom Renderer ab (Vulkan dreht y),
	// deshalb richtet der Blickvektor die Normale aus und nicht FRONT_FACING: Sonst zeigen alle Normalen nach innen,
	// und nur das Umgebungslicht kommt an (Sonne, Laternen und Lampen in den Läden blieben ohne Wirkung).
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	vec3 c = albedo.rgb;
	if (use_vertex_color > 0.5) {
		c *= COLOR.rgb;
	}
	float rough = roughness;
	if (stoff > -0.5) {
		float probe = probe_maske(v_world.xz);
		if (probe > 0.002) {
			// Karte auf die Hauptrichtung der Fläche gelegt (Lage im Modell); lange Achse waagerecht
			vec3 on = abs(normalize(cross(dFdx(v_obj), dFdy(v_obj)) + vec3(0.0, 1e-9, 0.0)));
			vec2 q = on.y > 0.6 ? v_obj.xz : (on.x > on.z ? v_obj.zy : v_obj.xy);
			vec3 k = mat_farbe(vec2(q.x, -q.y) / stoff_size, stoff);
			vec3 s = mat_flaeche(vec2(q.x, -q.y) / stoff_size, stoff);
			c *= mix(vec3(1.0), k, probe);
			rough = mix(rough, s.z, probe);
			if (probe_guete > 1) {
				NORMAL = mat_kippen(NORMAL, VERTEX, q, s.xy * probe);
			}
		}
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.2;
}
