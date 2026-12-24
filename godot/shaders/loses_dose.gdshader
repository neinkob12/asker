// Farbdose (Auftrag 69): Blech, Banderole mit eingefärbtem Band, innen Lackreste. COLOR.r = 1 auf dem Mantel.
shader_type spatial;
uniform sampler2D banderole : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 lack : source_color = vec3(0.8, 0.1, 0.1);
uniform float leer = 0.0;
varying vec3 ort;

void vertex() {
	ort = VERTEX;
}

void fragment() {
	float mantel = step(0.5, COLOR.r);
	vec3 bild = texture(banderole, UV).rgb;
	float band = mantel * smoothstep(0.30, 0.36, UV.y) * (1.0 - smoothstep(0.67, 0.71, UV.y)) * (1.0 - smoothstep(0.55, 0.9, bild.r));
	bild = mix(bild, lack, band);
	vec3 blech = vec3(0.62, 0.63, 0.64);
	// Läufer vom Rand: der Lack ist einmal übergeschwappt
	float w = atan(ort.x, ort.z);
	float tief = 0.012 + 0.034 * max(0.0, sin(w * 3.0 + 1.0) * sin(w * 7.3)) + leer * 0.012;
	float lauf = step(0.115 - tief, ort.y) * step(0.044, length(ort.xz));
	float innen = leer * (1.0 - step(0.0482, length(ort.xz))) * step(0.01, ort.y);
	float nass = max(lauf, innen);
	ALBEDO = mix(mix(blech, bild, mantel), lack, nass);
	METALLIC = (1.0 - mantel) * (1.0 - nass) * 0.85;
	ROUGHNESS = mix(mix(0.35, 0.55, mantel), 0.18, nass);
}
