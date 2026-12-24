// Was von einem abgerissenen Plakat an der Wand bleibt (Auftrag 69, Teil `posters`): das Plakat selbst, mit Rauschen aufgerissen. An den Rändern
// und Ecken klebt es am besten, an der Risskante sieht man das weiße Papier, daneben matten Kleister.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
instance uniform float samen = 0.0;
varying vec2 blatt;

void vertex() {
	blatt = VERTEX.xy / vec2(0.30, 0.42);
}

float wurf(vec2 p) {
	return fract(sin(dot(p + samen, vec2(127.1, 311.7))) * 43758.5453);
}

float rauschen(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wurf(i), wurf(i + vec2(1.0, 0.0)), f.x), mix(wurf(i + vec2(0.0, 1.0)), wurf(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec4 t = texture(atlas, UV);
	// quer gerissen: das Rauschen ist breiter als hoch, dazu feine Fasern
	float r = rauschen(blatt * vec2(1.7, 3.1) + samen) * 0.62 + rauschen(blatt * vec2(5.0, 11.0)) * 0.26 + rauschen(blatt * 34.0) * 0.12;
	float rand = max(abs(blatt.x), abs(blatt.y));
	float haelt = r + smoothstep(0.45, 1.0, rand) * 0.3 - 0.72;      // > 0: Papier klebt noch
	float kleber = smoothstep(-0.32, -0.05, haelt + 0.12 * rauschen(blatt * 9.0)) * 0.3;
	float weiss = 1.0 - smoothstep(0.0, 0.055, haelt);
	float papier = step(0.0, haelt);
	ALBEDO = mix(vec3(0.62, 0.59, 0.52), mix(t.rgb * 0.92, vec3(0.86, 0.84, 0.79), weiss), papier);
	ALPHA = max(papier, kleber) * step(0.45, t.a);
	ROUGHNESS = mix(0.45, 0.93, papier);
	SPECULAR = 0.3;
}
