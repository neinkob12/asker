// Flammen am Bildrand (Auftrag 66): der Spieler steht im Feuer oder seine Kleidung brennt. Dieselbe Gassimulation wie bei allen Flammen
// (`tools/sim_fire.py`), ein paar Karten groß und unscharf am unteren Rand und an den Seiten, die Mitte bleibt frei.
shader_type canvas_item;
render_mode blend_premul_alpha;

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform float amount = 0.0;

vec4 card(vec2 p, float mid, float width, float height, float seed) {
	vec2 uv = vec2((p.x - mid) / width + 0.5, (p.y - 1.04) / height + 1.0);
	if (uv.x <= 0.0 || uv.x >= 1.0 || uv.y <= 0.0 || uv.y >= 1.0) {
		return vec4(0.0);
	}
	float f = mod(TIME * 34.0 + seed * 64.0, 64.0);
	float i = floor(f);
	float j = mod(i + 1.0, 64.0);
	uv = clamp(uv, 0.004, 0.996);
	vec4 a = textureLod(sheet, (vec2(mod(i, 8.0), floor(i / 8.0)) + uv) / 8.0, 1.0);
	vec4 b = textureLod(sheet, (vec2(mod(j, 8.0), floor(j / 8.0)) + uv) / 8.0, 1.0);
	return mix(a, b, fract(f)) * smoothstep(0.0, 0.25, uv.x) * smoothstep(1.0, 0.75, uv.x) * smoothstep(0.0, 0.55, uv.y);
}

void fragment() {
	vec4 sum = vec4(0.0);
	for (int k = 0; k < 6; k++) {
		float s = float(k);
		float mid = -0.02 + s * 0.208;
		float tall = mix(0.34, 1.0, pow(abs(mid - 0.5) * 2.0, 1.6)) * amount;       // an den Seiten hoch, in der Mitte niedrig
		vec4 c = card(UV, mid, 0.44, max(tall, 0.01) * 1.25, fract(s * 0.37 + 0.11));
		sum = c + sum * (1.0 - c.a * 0.6);
	}
	vec3 light = sum.rgb * sum.rgb * 2.4;
	float low = smoothstep(0.55, 0.0, 1.0 - UV.y) * amount;
	COLOR = vec4(min(light, vec3(1.0)) * 0.85 + vec3(0.16, 0.045, 0.008) * low, min(sum.a * sum.a * 0.5, 0.6) * step(0.001, amount));
}
