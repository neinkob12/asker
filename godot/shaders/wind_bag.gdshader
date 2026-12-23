shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Dünne Tüte im Wind (Auftrag 66): zwei Folien aufeinander, unten und an den Seiten verschweißt, oben offen mit zwei Henkeln. Der Wind bläst
// sie auf (`luft`) und lässt sie flattern (`flattern`, Phase `takt` aus dem Spiel, damit sie in der Pause stillsteht).
// UV: x über die Breite, y von unten (0) bis zur Henkelspitze (1). COLOR.r = Seite der Folie (0 hinten, 1 vorn).

uniform float luft = 0.0;
uniform float flattern = 0.0;
uniform float takt = 0.0;
uniform vec2 masse = vec2(0.30, 0.52);
const float HENKEL = 0.70;            // ab hier teilt sich die Folie in zwei Henkel

vec3 form(vec2 uv, float side) {
	float u = uv.x * 2.0 - 1.0;
	float body = clamp(uv.y / HENKEL, 0.0, 1.0);
	float open = smoothstep(0.0, 0.55, body) * (1.0 - 0.35 * smoothstep(0.7, 1.0, body));
	float belly = luft * 0.105 * sqrt(max(0.0, 1.0 - u * u)) * open;
	// Knitter: fest in der Folie, aufgeblasen glatter
	float crease = sin(uv.x * 23.0 + uv.y * 9.0 + side * 2.1) * sin(uv.y * 17.0 - uv.x * 6.0 + side) * 0.006 * (1.0 - 0.5 * luft);
	// Flattern: Wellen laufen von der Schweißnaht zu den Henkeln und werden dorthin größer
	float grow = 0.15 + 0.85 * uv.y * uv.y;
	float wave = (sin(uv.y * 9.0 - takt * 11.0 + u * 1.7) * 0.030 + sin(uv.y * 17.0 - takt * 19.0 - u * 3.0 + side * 1.3) * 0.012) * grow * flattern;
	float w = masse.x * (1.0 - 0.22 * luft * open);
	vec3 p = vec3(u * w * 0.5, (uv.y - 0.42) * masse.y, 0.0);
	p.z = (side * 2.0 - 1.0) * (belly + 0.0015) + crease + wave;
	p.x += sin(uv.y * 7.0 - takt * 8.0) * 0.014 * flattern * uv.y;
	p.y -= abs(wave) * 0.4;
	return p;
}

void vertex() {
	vec3 p = form(UV, COLOR.r);
	vec3 a = form(UV + vec2(0.02, 0.0), COLOR.r) - p;
	vec3 b = form(UV + vec2(0.0, 0.02), COLOR.r) - p;
	VERTEX = p;
	NORMAL = normalize(cross(a, b)) * (COLOR.r * 2.0 - 1.0);
}

void fragment() {
	float u = abs(UV.x * 2.0 - 1.0);
	if (UV.y > HENKEL) {                                             // zwischen den Henkeln und außen herum ist nichts
		float h = (UV.y - HENKEL) / (1.0 - HENKEL);
		float inner = 0.42 + 0.10 * h;
		float dip = 1.0 - smoothstep(0.0, 0.18, h);
		if (u < inner * (1.0 - 0.35 * dip) && h > 0.02 || u > 0.98 - 0.08 * h || length(vec2((u - 0.68) * 1.4, max(h - 0.86, 0.0) * 3.0)) > 0.42 && h > 0.86) {
			discard;
		}
	}
	float stripe = smoothstep(0.46, 0.54, abs(fract(UV.x * 5.0 + 0.25) - 0.5) * 2.0);
	vec3 col = mix(vec3(0.62, 0.035, 0.03), vec3(0.80, 0.80, 0.81), stripe);
	float seam = smoothstep(0.035, 0.02, UV.y);
	col *= 1.0 - 0.25 * seam;
	ALBEDO = col;
	ROUGHNESS = 0.38;
	SPECULAR = 0.4;
	BACKLIGHT = col * 0.55;                                          // dünne Folie: Licht scheint durch
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
