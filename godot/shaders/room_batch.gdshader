// Gesammelte Kleinteile eines Raums in einem Netz: Farbe je Ecke (sRGB), die Alpha-Stelle trägt das Eigenleuchten (0 bis 1 = 0 bis 4).
// Flach geschattet, die Normale richtet sich am Blickvektor aus (siehe flat.gdshader).
shader_type spatial;
render_mode cull_back;

uniform float roughness = 0.85;

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	vec3 fn = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
	NORMAL = dot(fn, VIEW) < 0.0 ? -fn : fn;
	vec3 c = to_linear(COLOR.rgb);
	ALBEDO = c;
	EMISSION = c * COLOR.a * 4.0;
	ROUGHNESS = roughness;
	SPECULAR = 0.2;
}
