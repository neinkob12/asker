// Rauch und Dampf (Auftrag 66): Ballen aus der Gassimulation (`tools/sim_fire.py --art=qualm`, 8 × 8 Bilder), vom Tageslicht beleuchtet (nachts
// dunkel) und unten vom Feuer angeglüht. Bild: r = Licht von oben, g = Licht von unten, a = Dichte.
// COLOR = Farbe und Deckung, INSTANCE_CUSTOM.x = Drehung, .y = Alter 0..1, .z = Zufall.
shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float ember = 0.0;                                 // Glut an der Unterseite junger Ballen
varying float age;
varying float seed;
varying float dist;

void vertex() {
	age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	seed = INSTANCE_CUSTOM.z;
	float a = INSTANCE_CUSTOM.x * 0.25;                      // nur etwas geneigt: Licht kommt von oben
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 m = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	dist = length(m);
	float flip = fract(seed * 7.0) < 0.5 ? -1.0 : 1.0;
	m.xy += mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * (VERTEX.xy * vec2(flip, 1.0)) * s;
	POSITION = PROJECTION_MATRIX * vec4(m, 1.0);
	VERTEX = (inverse(VIEW_MATRIX * MODEL_MATRIX) * vec4(m, 1.0)).xyz;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

vec4 cell(float i, vec2 uv) {
	return texture(sheet, (vec2(mod(i, 8.0), floor(i / 8.0)) + clamp(uv, 0.004, 0.996)) / 8.0);
}

void fragment() {
	float f = 1.0 + age * 36.0;
	vec4 c = mix(cell(floor(f), UV), cell(floor(f) + 1.0, UV), fract(f));
	vec2 l = c.rg / max(c.a, 0.02);                          // vormultipliziert
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float soft = clamp((VERTEX.z - v.z / v.w) / 0.6, 0.0, 1.0);
	ALBEDO = COLOR.rgb * mix(0.35, 1.9, clamp(l.x, 0.0, 1.0));
	EMISSION = vec3(1.0, 0.24, 0.03) * ember * smoothstep(0.25, 0.0, age) * clamp(l.y, 0.0, 1.0) * 0.22;
	ALPHA = clamp(c.a * 1.15, 0.0, 1.0) * COLOR.a * soft * smoothstep(0.4, 2.2, dist);
	ROUGHNESS = 1.0;
}

// Tageslicht ja, aber das Flackerlicht des Brandes nur ein wenig: Sonst leuchtet die ganze schwarze Säule braun.
void light() {
	float share = LIGHT_IS_DIRECTIONAL ? 1.0 : 0.12;
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT) * 0.6 + 0.4, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI * share;
}
