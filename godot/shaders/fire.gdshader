// Flammen und Feuerball (Auftrag 66): Karten mit einer vorausberechneten Gassimulation (`tools/sim_fire.py`, 8 × 8 Bilder), zwischen den Bildern
// wird übergeblendet. Die Karte steht senkrecht und dreht sich nur um die Hochachse zur Kamera. Das Bild trägt leuchtendes Gas (rgb = Wurzel aus
// Licht / 6) und wie dicht Gas und Ruß sind (a), beides vormultipliziert: Schwarzer Qualm deckt zu, Flammen leuchten.
// Teilchen von `CPUParticles3D`: INSTANCE_CUSTOM.y = Alter 0..1, .z = Zufall je Teilchen.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_premul_alpha, fog_disabled;

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float glow = 1.0;
uniform float once = 0.0;                                  // 1 = läuft einmal über das Alter ab (Knall), 0 = Schleife
uniform float rate = 30.0;                                 // Bilder je Sekunde der Schleife
varying float age;
varying float seed;
varying float dist;

void vertex() {
	age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	seed = INSTANCE_CUSTOM.z;
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 to = CAMERA_POSITION_WORLD - at;
	dist = length(to);
	vec3 side = normalize(vec3(to.z, 0.0, -to.x) + vec3(0.0001, 0.0, 0.0));
	vec3 fwd = to / max(dist, 0.001);
	// von oben gesehen kippt die Karte zur Kamera, sonst verschwände sie zu einem Strich
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), cross(fwd, side), smoothstep(0.5, 0.95, abs(fwd.y))));
	float flip = fract(seed * 7.0) < 0.5 ? -1.0 : 1.0;       // gespiegelt sieht dieselbe Flamme anders aus
	vec3 p = at + side * VERTEX.x * flip * s + up * VERTEX.y * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}

vec4 cell(float i, vec2 uv) {
	return texture(sheet, (vec2(mod(i, 8.0), floor(i / 8.0)) + clamp(uv, 0.004, 0.996)) / 8.0);
}

void fragment() {
	float f = mix(mod(TIME * rate + seed * 64.0, 64.0), age * 62.9, once);
	float i = floor(f);
	vec4 c = mix(cell(i, UV), cell(mix(mod(i + 1.0, 64.0), min(i + 1.0, 63.0), once), UV), fract(f));
	vec3 light = c.rgb * c.rgb * 6.0;
	float show = mix(smoothstep(0.0, 0.25, age) * smoothstep(1.0, 0.65, age), smoothstep(1.0, 0.6, age), once);
	// weicher Übergang zu Blech und Boden, und direkt vor den Augen durchsichtiger
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	show *= clamp((VERTEX.z - v.z / v.w) / 0.3, 0.0, 1.0) * smoothstep(0.25, 1.3, dist) * COLOR.a;
	// der Qualm am Bildrand der Simulation läuft aus, sonst sähe man die Karte; unten läuft der Fuß der Flamme aus
	float rim = smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x) * smoothstep(0.0, 0.5, UV.y);
	show *= mix(rim, smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x), once) * smoothstep(1.0, 0.93, UV.y + 0.05 * sin(UV.x * 40.0 + seed * 9.0) * (1.0 - once));
	ALBEDO = light * glow * COLOR.rgb * show;
	ALPHA = c.a * show;
	PREMUL_ALPHA_FACTOR = 1.0;
}
