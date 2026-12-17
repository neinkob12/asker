// Hände und Ärmel in Ego-Sicht: flach schattiert wie `flat`, dazu eine leichte Eigenhelligkeit und ein weicher Rand,
// damit die Hände auch in der Nacht lesbar bleiben (statt schwarz).
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float lift = 0.3;

void fragment() {
	// Normale zur Kamera ausrichten (Begründung in flat.gdshader)
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	ALBEDO = albedo.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	EMISSION = albedo.rgb * (lift + rim * 0.2);
}
