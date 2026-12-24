// Fenster und Positionslichter der Schiffe (Auftrag 67): bei Tag dunkles Glas, nachts leuchten sie in ihrer Farbe.
shader_type spatial;
render_mode cull_back;

global uniform float probe_nacht;

void fragment() {
	ALBEDO = mix(vec3(0.05, 0.065, 0.08), COLOR.rgb * 0.2, 0.25);
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
	EMISSION = COLOR.rgb * probe_nacht * 1.5;
}
