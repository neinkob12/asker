// Flächig geschattetes Low Poly: Normale je Dreieck aus den Bildschirmableitungen, matte Farbe.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.9;
uniform float use_vertex_color = 1.0;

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
	ALBEDO = c;
	ROUGHNESS = roughness;
	SPECULAR = 0.2;
}
