// Bremsspur (Auftrag 67, `details/car_marks.gd`): ein Netz für alle Spuren, jedes Viereck trägt seine Geburt und Stärke selbst.
// CUSTOM0 = (Zeit der Entstehung, Weg entlang der Spur in m, Stärke 0..1, 0 = Gummi / 1 = aufgerissene Erde); die Ecke folgt aus VERTEX_ID.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;      // Dunst legte sich wie Milch auf das Schwarz

uniform float now = 0.0;
uniform float life = 90.0;
uniform float fade = 25.0;
varying float v_k;
varying float v_earth;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	int c = VERTEX_ID % 4;
	UV = vec2((c == 1 || c == 2) ? 1.0 : 0.0, CUSTOM0.y);
	v_k = CUSTOM0.z * clamp((life - (now - CUSTOM0.x)) / fade, 0.0, 1.0);
	v_earth = CUSTOM0.w;
	// ein Hauch zur Kamera hin: Weit weg flackern Spur und Fahrbahn sonst durcheinander, im Bild ändert das nichts
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9985;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float x = UV.x;
	// zwei dunklere Schultern, weiche Ränder, Rillen des Profils und Körnung des Asphalts
	float side = smoothstep(0.0, 0.10, x) * smoothstep(1.0, 0.90, x);
	float shoulder = 0.72 + 0.28 * smoothstep(0.18, 0.46, abs(x - 0.5));
	float groove = 1.0 - 0.30 * smoothstep(0.35, 0.5, abs(fract(x * 4.0) - 0.5)) * (1.0 - v_earth);
	float grain = mix(0.62, 1.0, noise(vec2(x * 9.0, UV.y * 5.0))) * mix(0.75, 1.0, noise(vec2(x * 60.0, UV.y * 55.0)));
	ALBEDO = mix(vec3(0.010, 0.010, 0.011), vec3(0.065, 0.040, 0.022) * mix(0.6, 1.2, noise(UV * vec2(12.0, 14.0))), v_earth);
	ALPHA = clamp(v_k * side * shoulder * groove * grain * mix(0.92, 1.1, v_earth), 0.0, 1.0);
}
