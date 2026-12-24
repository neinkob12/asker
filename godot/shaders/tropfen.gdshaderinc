// Regen auf Blech und Glas der Autos (Auftrag 67): Tropfen sitzen in Zellen, wachsen, laufen ab und kommen neu. Nichts wird geladen.
global uniform float wetter_nass;             // 0 trocken bis 1
global uniform float wetter_regen;            // 0 bis 1, solange es fällt

// Tropfen in Metern der Fläche `p`. Rückgabe: xy = Neigung der Oberfläche, z = Deckung. `jung` 0 = eben abgewischt, 1 = lange nicht.
vec3 tropfen(vec2 p, float zelle, float dichte, float jung, float zeit) {
	vec2 g = p / zelle;
	vec2 c = floor(g);
	float h = hash21(c + 3.7);
	float lauf = fract(h * 7.0 + zeit * (0.10 + 0.25 * h));
	float da = step(hash21(c + 11.0), dichte * clamp(jung * 1.6 - 0.3 * h, 0.0, 1.0));
	vec2 mitte = 0.5 + 0.44 * (vec2(hash21(c + 5.0), hash21(c + 8.0)) - 0.5);
	float gross = (0.14 + 0.24 * h * h) * smoothstep(0.0, 0.25, lauf) * smoothstep(1.0, 0.85, lauf) * da;
	vec2 q = fract(g) - mitte;
	float r = length(q * vec2(1.0, 0.86)) / max(gross, 0.001);
	float z = smoothstep(1.0, 0.75, r);
	return vec3(q / max(gross, 0.001) * z * step(r, 1.0), z);
}

// Rinnsal: schmale Bahnen, in denen ein dicker Tropfen herunterläuft und eine nasse Spur zieht
vec3 rinnsal(vec2 p, float breite, float dichte, float zeit) {
	float x = p.x / breite + 0.35 * sin(p.y * 9.0 + floor(p.x / breite) * 4.0) * 0.4;
	float c = floor(x);
	float h = hash21(vec2(c, 2.0));
	float an = step(h, dichte);
	float t = fract(p.y / 0.55 + zeit * (0.12 + 0.3 * h) + h * 9.0);      // 0 = Kopf, nach oben die Spur
	float w = mix(0.20, 0.05, smoothstep(0.0, 0.12, t));
	float d = (fract(x) - 0.5) / w;
	float z = smoothstep(1.0, 0.4, abs(d)) * smoothstep(0.55, 0.0, t) * smoothstep(0.0, 0.02, t) * an;
	return vec3(d * z, 0.0, z);
}

// Neigung der Blechnormale im Raum des Autos (nah: Tropfen, fern nichts)
vec3 nasses_blech(vec3 teil, vec3 n, float weit, float zeit) {
	float nah = 1.0 - smoothstep(5.0, 11.0, weit);
	if (nah < 0.01) {
		return vec3(0.0);
	}
	vec3 a = abs(n);
	if (a.y > 0.6) {
		vec3 t = tropfen(teil.xz, 0.022, 0.75 * wetter_nass, 1.0, 0.0);
		return vec3(t.x, 0.0, t.y) * 0.45 * nah;
	}
	vec2 p = a.x > a.z ? teil.zy : teil.xy;
	vec3 t = tropfen(p, 0.020, 0.55 * wetter_nass, 1.0, 0.0) + rinnsal(p, 0.05, 0.35 * wetter_regen, zeit);
	return (a.x > a.z ? vec3(0.0, t.y, t.x) : vec3(t.x, t.y, 0.0)) * 0.4 * nah;
}
