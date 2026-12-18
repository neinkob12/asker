// Hände, Ärmel und Requisiten in Ego-Sicht: Stoff mit weichen oder flachen Normalen, Falten über die Vertex-Farbe, leichte
// Eigenhelligkeit und ein weicher Rand, damit alles auch in der Nacht lesbar bleibt (statt schwarz).
// `smooth_normals` = 1: Normalen aus dem Mesh (Ärmel), 0: flach aus den Bildschirmableitungen (Requisiten, Würfel).
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float lift = 0.3;
uniform float smooth_normals = 0.0;

void fragment() {
	if (smooth_normals < 0.5) {
		// Normale zur Kamera ausrichten (Begründung in flat.gdshader)
		vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	}
	vec3 c = albedo.rgb * pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	EMISSION = c * (lift + rim * 0.2);
}
