// Flächig geschattetes Low Poly: Normale je Dreieck aus den Bildschirmableitungen, matte Farbe.
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.9;
uniform float use_vertex_color = 1.0;

void fragment() {
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = FRONT_FACING ? flat_n : -flat_n;
	vec3 c = albedo.rgb;
	if (use_vertex_color > 0.5) {
		c *= COLOR.rgb;
	}
	ALBEDO = c;
	ROUGHNESS = roughness;
	SPECULAR = 0.2;
}
