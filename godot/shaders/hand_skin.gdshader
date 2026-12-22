// Haut der Ego-Hände (Auftrag 55): weiche Normalen, weiche Beleuchtung mit gedehntem Hell-Dunkel-Übergang (der Rand wird warm
// und rötlich wie bei Streulicht unter der Haut), Nägel mit Glanz. Vertex-Farbe: rgb = Abdunklung (Falten, Knöchel, Tattoo),
// a = Nagelmaske. Der Hautton kommt aus `albedo`, `nail` ist die Nagelfarbe.
shader_type spatial;
render_mode cull_disabled;      // beide Seiten: wo der Arm an der nahen Ebene der Kamera angeschnitten wird, bleibt er geschlossen (innen sichtbar)

uniform vec4 albedo : source_color = vec4(0.7, 0.52, 0.41, 1.0);
uniform vec4 nail : source_color = vec4(0.86, 0.66, 0.62, 1.0);
uniform float lift = 0.06;
uniform float warmth = 0.3;
uniform float wrap = 0.38;
// Obergrenze für das direkte Licht EINER Lichtquelle auf der Haut (hellster Farbkanal; Farbton bleibt). Eine Faust, die im Schlag nach
// vorn und in die Sonne dreht, kam mit Sonne und Umgebungslicht auf rund 1,4 bis 1,9 und lag damit über der Glühschwelle
// (`glow_hdr_threshold`, am Tag 1,1): ein weißer Schleier um die Faust. Mit 0,25 bleibt der hellste Hautton darunter (Rechnung in
// tools/check_fixes.gd). Schwächere Lichter (Laternen, Mond, Taschenlampe) bleiben unberührt. 100.0 = keine Grenze.
uniform float direct_cap = 100.0;
// Stil (`HandStyle`): `flat_shade` 1 = jede Fläche einzeln schattiert (kantiges Low Poly), `toon` 1 = Licht in zwei Stufen,
// `gloss` 0 = ganz matt (kein Glanzlicht, kein heller Rand, matte Nägel), 1 = wie früher.
uniform float flat_shade = 0.0;
uniform float toon = 0.0;
uniform float gloss = 1.0;
// `facet` > 0: Flächen je nach Richtung zur Kamera heller oder dunkler (festes Licht von oben links vorn, unabhängig von der Welt),
// damit die Form der kantigen Hand auch im flachen Abendlicht lesbar bleibt.
uniform float facet = 0.0;

// Nahes Ausblenden: was weniger als `fade_near` vor der Kamera liegt, verschwindet ganz, bis `fade_far` dünnt es per Raster aus.
// So füllen Ellbogen und Ärmel, die dicht vor der Kamera vorbeigehen, nie das Bild (und die nahe Ebene schneidet nichts auf).
uniform float fade_near = 0.0;
uniform float fade_far = 0.0;
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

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
	if (flat_shade > 0.5) {
		// Normale zur Kamera ausrichten (Begründung in flat.gdshader)
		vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)) + vec3(0.0, 0.0, 1e-12));
		NORMAL = dot(flat_n, VIEW) < 0.0 ? -flat_n : flat_n;
	}
	vec3 shade = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec3 base = mix(albedo.rgb * shade, nail.rgb * (0.7 + 0.3 * shade), COLOR.a);
	if (facet > 0.0) {
		float key = dot(normalize(NORMAL), normalize(vec3(-0.35, 0.8, 0.45)));
		base *= mix(1.0, mix(0.62, 1.12, key * 0.5 + 0.5), facet);
	}
	ALBEDO = base;
	ROUGHNESS = mix(1.0, mix(0.66, 0.28, COLOR.a), gloss);
	SPECULAR = 0.35 * gloss;
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 2.2);
	// am Rand scheint das Blut durch: wärmer und etwas heller
	EMISSION = base * lift + vec3(0.62, 0.18, 0.1) * albedo.rgb * rim * warmth * 0.35 * gloss;
}

void light() {
	float ndl = dot(normalize(NORMAL), LIGHT);
	float d = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	d = mix(d, 0.3 + 0.7 * smoothstep(0.42, 0.5, d), toon);
	float zone = smoothstep(0.0, 0.3, d) * (1.0 - smoothstep(0.3, 0.75, d));
	vec3 tint = mix(vec3(1.0), vec3(1.0, 0.6, 0.48), zone * 0.55 * gloss);
	vec3 direct = LIGHT_COLOR * ATTENUATION * d * tint / 3.14159265;
	float peak = max(direct.r, max(direct.g, direct.b));
	DIFFUSE_LIGHT += direct * min(1.0, direct_cap / max(peak, 0.0001));
	vec3 h = normalize(LIGHT + VIEW);
	float s = pow(clamp(dot(normalize(NORMAL), h), 0.0, 1.0), mix(18.0, 90.0, 1.0 - ROUGHNESS));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * s * 0.05 * (1.0 - ROUGHNESS + 0.2) * gloss;
}
