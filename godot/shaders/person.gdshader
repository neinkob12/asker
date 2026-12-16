// Mannequin einfärben: Die Teile (Oberteil, Hose, Haut, Schuhe) stehen als Masken in der Vertex-Farbe.
shader_type spatial;
render_mode cull_back;

uniform vec3 shirt : source_color = vec3(0.4, 0.4, 0.45);
uniform vec3 pants : source_color = vec3(0.1, 0.12, 0.2);
uniform vec3 skin : source_color = vec3(0.8, 0.6, 0.5);
uniform vec3 shoes : source_color = vec3(0.05, 0.05, 0.05);
uniform vec3 hair : source_color = vec3(0.1, 0.07, 0.05);

void fragment() {
	vec3 c = skin;
	c = mix(c, hair, COLOR.b);
	c = mix(c, shirt, COLOR.r);
	c = mix(c, pants, COLOR.g);
	c = mix(c, shoes, COLOR.a);
	ALBEDO = c;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
}
