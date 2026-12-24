// Altes Autonetz unter dem feinen (Auftrag 68, `auto_fein.gd`): unsichtbar, wirft aber weiter den Schatten.
shader_type spatial;
render_mode cull_back, unshaded;

uniform float schatten = 1.0;

void vertex() {
	if (schatten < 0.5 || !IN_SHADOW_PASS) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	ALBEDO = vec3(0.0);
}
