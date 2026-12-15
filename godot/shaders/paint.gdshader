// Autolack: Farbe je Auto (Uniform) oder je Instanz (MultiMesh, INSTANCE_CUSTOM.rgb), Verdeckung kommt aus der Vertex-Farbe.
shader_type spatial;
render_mode cull_back;

uniform vec3 tint : source_color = vec3(0.5, 0.5, 0.5);
varying vec3 v_tint;

void vertex() {
	v_tint = tint;
	if (dot(INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.rgb) > 0.0001) {
		v_tint = INSTANCE_CUSTOM.rgb;
	}
}

void fragment() {
	ALBEDO = v_tint * COLOR.rgb;
	METALLIC = 0.45;
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
	CLEARCOAT = 0.8;
	CLEARCOAT_ROUGHNESS = 0.08;
}
