// Haut der echten Hände (Auftrag 66, Stil `echt`): Farbe, Normalen und Rauheit aus Texturen (`tools/build_hands_real.py`). Das Licht wandert unter
// der Haut weiter: Rot reicht über die Schattengrenze hinaus, Blau kaum. Zwei Glanzschichten (Haut matt, Fett und Nägel schärfer).
// `haut_orm`: r = Mulden, g = Rauheit, b = dünne Stellen (Kuppen, Finger), an denen Licht durchscheint.
shader_type spatial;
render_mode cull_disabled;      // wo die nahe Ebene den Arm anschneidet, bleibt er geschlossen

uniform sampler2D farbe : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normalen : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec3 ton = vec3(1.0);           // Hautton des Looks gegen den Ton der Textur (linear)
uniform float lift = 0.04;
uniform float relief = 1.0;
uniform float form = 0.42;               // gleichmäßiges Licht macht Hände flach: feste Aufhellung von links oben, damit Knöchel und Sehnen lesbar bleiben
uniform float direct_cap = 100.0;       // wie in hand_skin.gdshader: kein weißer Schleier um die Faust in der Sonne
uniform float fade_near = 0.0;
uniform float fade_far = 0.0;
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
varying float duenn;

void near_fade(vec2 frag, float view_z) {
	if (fade_far <= 0.0) {
		return;
	}
	float k = clamp((-view_z - fade_near) / max(fade_far - fade_near, 0.001), 0.0, 1.0);
	int idx = int(mod(frag.x, 4.0)) + 4 * int(mod(frag.y, 4.0));
	if (k < (BAYER[idx] + 0.5) / 16.0) {
		discard;
	}
}

void fragment() {
	near_fade(FRAGCOORD.xy, VERTEX.z);
	vec3 o = texture(orm, UV).rgb;
	vec3 base = texture(farbe, UV).rgb * ton;
	ALBEDO = base * mix(0.72, 1.0, o.r);
	NORMAL_MAP = texture(normalen, UV).rgb;
	NORMAL_MAP_DEPTH = relief;
	ROUGHNESS = clamp(o.g, 0.2, 0.9);
	SPECULAR = 0.32;
	AO = mix(0.55, 1.0, o.r);
	AO_LIGHT_AFFECT = 0.25;
	duenn = o.b;
	vec3 bn = normalize(NORMAL + (TANGENT * (NORMAL_MAP.x * 2.0 - 1.0) + BINORMAL * (NORMAL_MAP.y * 2.0 - 1.0)) * relief);
	float key = dot(bn, normalize(vec3(-0.4, 0.75, 0.5))) * 0.5 + 0.5;
	vec3 shade = mix(vec3(1.0), mix(vec3(0.50, 0.40, 0.38), vec3(1.16), smoothstep(0.12, 0.98, key)), form);
	ALBEDO *= shade;
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	EMISSION = base * lift + base * vec3(0.7, 0.25, 0.16) * pow(1.0 - ndv, 3.0) * lift * 0.8;
}

float ggx(float ndh, float a) {
	float a2 = a * a;
	float d = ndh * ndh * (a2 - 1.0) + 1.0;
	return a2 / (3.14159265 * d * d);
}

void light() {
	vec3 n = normalize(NORMAL);
	float ndl = dot(n, LIGHT);
	// je Farbe ein anderer Übergang: Rot läuft am weitesten in den Schatten
	vec3 w = vec3(0.34, 0.14, 0.09) + vec3(0.16, 0.04, 0.02) * duenn;
	vec3 d = clamp((vec3(ndl) + w) / (1.0 + w), 0.0, 1.0);
	d *= mix(vec3(1.0), d, 0.35);
	vec3 direct = LIGHT_COLOR * ATTENUATION * d / 3.14159265;
	float peak = max(direct.r, max(direct.g, direct.b));
	float cap = min(1.0, direct_cap / max(peak, 0.0001));
	DIFFUSE_LIGHT += direct * cap;
	vec3 h = normalize(LIGHT + VIEW);
	float ndh = clamp(dot(n, h), 0.0, 1.0);
	float ndv = clamp(dot(n, VIEW), 0.02, 1.0);
	float fr = 0.028 + 0.972 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	float a1 = ROUGHNESS * ROUGHNESS;
	float a2 = a1 * 0.45;
	float vis = 0.25 / max(mix(ndv, 1.0, a1 * 0.5) * mix(clamp(ndl, 0.0, 1.0), 1.0, a1 * 0.5), 0.05);
	float s = mix(ggx(ndh, a1), ggx(ndh, a2), 0.18) * fr * vis * clamp(ndl, 0.0, 1.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * min(s, 1.2) * cap;
}
