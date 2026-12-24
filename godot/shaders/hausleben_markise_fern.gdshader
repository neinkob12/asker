// Ferne Markisen (Auftrag 69): alle der Stadt in einem MultiMesh. INSTANCE_CUSTOM: x = weg (0 eingerollt, 1 draußen), y = Streifen, z = zweite Farbe (24 Bit),
// w = Gehrung (1 links, 2 rechts, 3 beide). COLOR = erste Farbe. UV = quer 0..1 und Rolle..Rohr, UV2.x = Teil (0 Kasten, 1 Tuch, 2 Volant).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

global uniform float wetter_regen;
global uniform float probe_nacht;

varying flat vec4 v_daten;
varying flat vec3 v_eins;

void vertex() {
	v_daten = INSTANCE_CUSTOM;
	v_eins = COLOR.rgb;
	float s = 0.055 + 1.305 * INSTANCE_CUSTOM.x;
	float quer = length(MODEL_MATRIX[0].xyz);
	if (UV2.x > 0.5) {
		float ecke = 0.0;
		if (UV.x < 0.01 && mod(INSTANCE_CUSTOM.w, 2.0) > 0.5) {
			ecke = -1.59;
		} else if (UV.x > 0.99 && INSTANCE_CUSTOM.w > 1.5) {
			ecke = 1.59;
		}
		VERTEX.x += ecke * UV.y * INSTANCE_CUSTOM.x / quer;
		VERTEX.y += 2.77 - 0.3652 * s * UV.y;
		VERTEX.z += 0.33 + 0.9309 * s * UV.y;
	}
}

void fragment() {
	vec3 b = vec3(mod(floor(v_daten.z / 65536.0), 256.0), mod(floor(v_daten.z / 256.0), 256.0), mod(v_daten.z, 256.0)) / 255.0;
	vec3 c = mod(floor(clamp(UV.x, 0.0, 0.999) * v_daten.y), 2.0) < 0.5 ? v_eins : pow(b, vec3(2.2));
	c = UV2.x < 0.5 ? vec3(0.55) : c * (UV2.x > 1.5 ? 0.92 : 1.0);
	ALBEDO = c * (1.0 - 0.3 * clamp(wetter_regen * 1.4, 0.0, 1.0));
	BACKLIGHT = c * 0.5;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	EMISSION = c * vec3(1.0, 0.74, 0.46) * probe_nacht * 0.12;
	if (dot(NORMAL, VIEW) < 0.0) {
		NORMAL = -NORMAL;
	}
}
