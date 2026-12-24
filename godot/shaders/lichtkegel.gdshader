// Lichtkegel unter einer Laterne (Auftrag 57): Dunst im Licht als dünner, additiver Mantel. Zur Mitte dichter (Blick auf die Fläche),
// nach unten schwächer; bei Regen und Nebel (`dunst`) deutlicher. Nur im Bereich der Grafikprobe.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "common.gdshaderinc"
#include "material.gdshaderinc"
#include "platz.gdshaderinc"
#include "zuendung.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float dunst : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.7, 0.4);

varying vec3 v_world;
varying flat float v_an;

void vertex() {
	v_an = night * zuendung(MODEL_MATRIX[3].xz, night);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float seite = pow(abs(dot(normalize(NORMAL), VIEW)), 2.5);
	float hoch = pow(1.0 - clamp(UV.y * 2.0, 0.0, 1.0), 1.6);
	float schwaden = 0.7 + 0.6 * vnoise(vec2(v_world.x + v_world.z, v_world.y * 1.3 - TIME * 0.12) * 1.4);
	float nah = smoothstep(0.6, 3.0, -VERTEX.z);
	ALBEDO = tint * seite * hoch * schwaden * nah * v_an * mix(0.16, 0.3, dunst) * probe_maske() * (1.0 - 0.75 * platz_maske(v_world));   // am Vorzeige-Platz leuchtet der Dunst im Raum selbst
}
