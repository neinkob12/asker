// Kleckse und Scherben (Auftrag 69, Teil `splats`): ein Zug für alle. INSTANCE_CUSTOM = (Feld, Kernfarbe: R und G je 5 Bit in y, B in z, Laufen 0..1),
// COLOR = Farbe mit Deckung (A), Glanz steckt im Bruchteil des Feldes.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D kleckse : filter_linear_mipmap;
varying flat vec4 extra;

void vertex() {
	extra = INSTANCE_CUSTOM;
}

float dicke(vec2 uv, vec2 feld) {
	return texture(kleckse, (feld + clamp(uv, 0.012, 0.988)) / vec2(4.0, 2.0)).r;
}

void fragment() {
	float nr = floor(extra.x);
	float glanz = fract(extra.x) / 0.98;
	vec2 feld = vec2(mod(nr, 4.0), floor(nr / 4.0));
	vec2 uv = UV;
	// Laufen: die untere Hälfte (V nach unten) wird in Bahnen lang gezogen
	float lauf = extra.w;
	if (lauf > 0.001) {
		uv.y *= 1.0 + 0.8 * lauf;                  // so viel länger ist auch das Viereck (`Splats._write`)
		if (uv.y > 0.5) {
			float bahn = 0.12 + 0.88 * pow(abs(sin(uv.x * 21.0 + nr)) * (0.4 + 0.6 * abs(sin(uv.x * 8.0))), 2.0);
			uv.y = 0.5 + (uv.y - 0.5) / (1.0 + lauf * 1.6 * bahn);
		}
	}
	vec4 t = textureLod(kleckse, (feld + clamp(uv, 0.012, 0.988)) / vec2(4.0, 2.0), max(0.0, log2(length(fwidth(UV)) * 256.0)));
	vec3 kern = vec3(floor(extra.y / 32.0) / 31.0, mod(extra.y, 32.0) / 31.0, extra.z);
	float mitte = nr < 6.0 ? t.g : step(0.5, t.g);
	ALBEDO = mix(COLOR.rgb, kern, mitte) * (nr < 6.0 ? 0.82 + 0.25 * t.r : 0.55 + 0.6 * t.r);
	ALPHA = t.a * mix(COLOR.a * (nr < 4.0 ? 0.55 + 0.6 * t.r : 1.0), min(1.0, COLOR.a * 2.2), mitte);
	float e = 0.006;
	vec2 g = vec2(dicke(uv + vec2(e, 0.0), feld) - dicke(uv - vec2(e, 0.0), feld), dicke(uv + vec2(0.0, e), feld) - dicke(uv - vec2(0.0, e), feld));
	NORMAL = normalize(NORMAL - (TANGENT * g.x - BINORMAL * g.y) * (nr < 6.0 ? 1.1 : 0.4));
	ROUGHNESS = mix(0.95, 0.12, glanz);
	SPECULAR = 0.5;
}
