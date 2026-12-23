// Bordsteine, Mörtel und Rinne in der Nähe (Auftrag 66, scripts/curb_stones.gd). COLOR: r = Art (0 Stein, 0.5 Rinne, 1 Mörtel), g = Ton des Steins,
// b = Bruchfläche, a = Moos und Schmutz. UV2.x unter 0: Beiwerk (-1 Halm, -2 Laub). UV: x = Meter entlang, y = Meter über das Profil (Rinne: Meter von der Kante weg). UV2: Länge des Steins, Würfel.
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "material.gdshaderinc"

uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float puddle : hint_range(0.0, 1.0) = 0.0;
uniform float ripples : hint_range(0.0, 1.0) = 0.0;
uniform vec2 near_at = vec2(0.0);
uniform float near_r = 0.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Oberfläche aus einer Höhe in Metern (auch an der senkrechten Seite): Neigung der Normalen über die Ableitungen im Bild
vec3 relief(vec3 pos, vec3 n, float h) {
	vec3 dx = dFdx(pos);
	vec3 dy = dFdy(pos);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(max(abs(det), 1e-9) * n - g);
}


void fragment() {
	// weicher Wechsel zur einfachen Kante der Ferne (Gegenstück in ground.gdshaderinc)
	float weg = smoothstep(near_r - 7.0, near_r - 1.0, distance(v_world.xz, near_at));
	if (fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) < weg) {
		discard;
	}
	vec2 p = v_world.xz;
	float px = max(length(dFdx(v_world)), length(dFdy(v_world)));
	float nah = 1.0 - smoothstep(0.004, 0.02, px);
	float seed = floor(UV2.y * 255.0 + 0.5) / 255.0;
	float moos = COLOR.a;
	float fein = mix(0.5, vnoise(p * 61.0 + v_world.y * 90.0), 1.0 - smoothstep(0.004, 0.012, px));
	float n1 = vnoise(p * 1.9);
	float n2 = vnoise(p * 9.0 + v_world.y * 31.0);
	vec3 ng = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 albedo;
	float rough;
	vec2 nrm = vec2(0.0);
	float h = 0.0;                      // Höhe der Oberfläche (m) für `relief`
	vec2 gran = vec2(0.0);
	vec2 neig = vec2(0.0);              // Neigung aus der Granitkarte, gilt auf jeder Seite des Steins
	if (UV2.x < -1.5) {
		vec3 laub = mix(mix(vec3(0.16, 0.085, 0.03), vec3(0.21, 0.15, 0.045), step(0.4, COLOR.g)), vec3(0.085, 0.09, 0.035), step(0.8, COLOR.g));
		albedo = laub * (0.7 + 0.5 * fein);
		rough = 0.8;
	} else if (UV2.x < -0.5) {
		albedo = mix(vec3(0.05, 0.075, 0.022), mix(vec3(0.11, 0.16, 0.045), vec3(0.2, 0.18, 0.08), step(0.7, COLOR.g)), UV.y);
		rough = 0.85;
	} else if (COLOR.r < 0.25) {
		// Granit aus dem Sammelbild (1 m je Feld): jeder Stein ein eigener Ausschnitt, dazu dieselbe Karte gröber, damit auch aus ein paar
		// Metern noch Zeichnung zu sehen ist
		gran = vec2(UV.x, -UV.y) + vec2(seed * 7.3, seed * 3.1);
		vec3 c = mat_farbe(gran * 1.7, M_GRANIT);
		c = mix(vec3(1.0), c, 0.85);
		vec3 grob = mat_farbe(gran * 0.6 + 0.37, M_GRANIT);
		vec3 s = mat_flaeche(gran * 1.7, M_GRANIT);
		float korn = clamp(1.0 + (dot(c, vec3(0.3333)) - 1.0) * 1.2, 0.0, 2.5);
		float hoch = v_world.y;
		float front = 1.0 - smoothstep(0.3, 0.8, ng.y);
		// Granit in drei Tönen, dazu einzelne Steine aus Basalt
		vec3 base = mix(vec3(0.135, 0.138, 0.142), vec3(0.235, 0.236, 0.236), COLOR.g);
		base = mix(base, vec3(0.095, 0.098, 0.105), step(0.93, fract(seed * 7.31)));
		base *= mix(vec3(1.0), vec3(1.07, 1.0, 0.93), step(0.6, fract(seed * 5.13)));
		albedo = base * c * mix(1.0, dot(grob, vec3(0.3333)), 0.22);
		// oben glatt gelaufen, die Seite bleibt rau und dunkler im Korn
		albedo = mix(albedo, albedo * mix(vec3(1.0), c, 0.15), front);
		// Schmutz an der Seite: feuchter Saum am Fuß, Spritzer vom Rinnstein, die im Korn sitzen bleiben, Ablauffahnen
		float saum = 1.0 - smoothstep(0.004, 0.03 + 0.045 * n2, hoch);
		float spritz = (1.0 - smoothstep(0.03, 0.135, hoch + 0.05 * (n1 - 0.5))) * smoothstep(1.35, 0.75, korn);
		albedo = mix(albedo, vec3(0.055, 0.049, 0.041) * (0.7 + 0.5 * korn), front * max(saum * 0.9, spritz * 0.75));
		float fahne = smoothstep(0.55, 0.8, vnoise(vec2(UV.x * 21.0 + seed * 9.0, hoch * 2.0))) * smoothstep(0.0, 0.05, UV2.x - UV.x);
		albedo *= 1.0 - 0.32 * fahne * front;
		// Reifen streifen waagerecht: dunkler Gummi in langen Strichen, im Korn unterbrochen
		float strich = vnoise(vec2(UV.x * 2.2 + seed * 40.0, hoch * 85.0));
		float gummi = smoothstep(0.58, 0.75, strich) * smoothstep(0.35, 0.6, vnoise(p * 0.7 + 21.0)) * smoothstep(0.035, 0.06, hoch) * smoothstep(0.75, 1.15, korn);
		albedo = mix(albedo, vec3(0.032), front * gummi * 0.75);
		// helle Schrammen von Felgen
		float felge = smoothstep(0.93, 0.965, vnoise(vec2(UV.x * 3.1 + seed * 17.0, hoch * 230.0 + UV.x * 6.0))) * step(0.55, fract(seed * 2.77)) * nah;
		albedo = mix(albedo, base * 2.0, front * felge * 0.6);
		// Kante abgestoßen: heller, wo die Rundung beginnt
		float grat = smoothstep(0.25, 0.5, ng.y) * (1.0 - smoothstep(0.7, 0.95, ng.y));
		albedo *= 1.0 + 0.22 * grat * smoothstep(0.35, 0.7, n2);
		float rand = min(UV.x, UV2.x - UV.x) + (n2 - 0.5) * 0.008;
		albedo *= mix(1.0, mix(0.5, 1.0, smoothstep(0.0, 0.014, rand)), nah);
		albedo *= 0.88 + 0.24 * n1;
		float risslage = UV2.x * (0.25 + 0.5 * fract(seed * 5.77)) + (vnoise(vec2(UV.y * 22.0, seed * 50.0)) - 0.5) * 0.07 + (vnoise(vec2(UV.y * 90.0, seed * 31.0)) - 0.5) * 0.012;
		float riss = step(0.88, fract(seed * 3.91)) * (1.0 - smoothstep(0.0006, 0.0018 + px * 0.6, abs(UV.x - risslage))) * nah;
		albedo *= 1.0 - 0.7 * riss;
		vec2 fl = vec2(UV.x + seed * 13.0, UV.y);
		float flechte = smoothstep(0.80, 0.86, vnoise(fl * 27.0 + 40.0) * 0.8 + 0.12 * korn) * (1.0 - front) * step(0.35, COLOR.g);
		albedo = mix(albedo, mix(vec3(0.42, 0.42, 0.34), vec3(0.36, 0.3, 0.08), step(0.75, fract(seed * 9.3))), flechte * 0.5);
		float gum = step(0.86, hash21(floor(fl * 5.0))) * (1.0 - front) * (1.0 - smoothstep(0.009, 0.012, length((fract(fl * 5.0) - 0.5) / 5.0)));
		albedo = mix(albedo, vec3(0.06, 0.058, 0.056), gum * 0.75);
		// Bruch: helles, raues Korn
		albedo = mix(albedo, base * c * 1.3, COLOR.b * 0.8);
		// Moos sitzt an den Fugen und unten, zuerst in den Tiefen des Korns
		float gruen = moos * smoothstep(0.62, 0.95, n2 * 0.55 + 0.45 * smoothstep(1.3, 0.6, korn) + 0.45 * (1.0 - smoothstep(0.0, 0.05, rand)) + 0.25 * (1.0 - smoothstep(0.0, 0.05, hoch)));
		albedo = mix(albedo, vec3(0.062, 0.078, 0.03) * (0.7 + 0.6 * n2), gruen * 0.8);
		rough = mix(clamp(s.z, 0.6, 1.0), 0.95, max(COLOR.b, gruen));
		neig = s.xy * mix(0.4, 0.85, max(front, COLOR.b)) * (1.0 - 0.5 * gruen);
	} else if (COLOR.r < 0.75) {
		// Rinne: zwei Reihen Großpflaster längs zur Kante, zum Asphalt hin ausgefranst und halb zugeteert
		float quer = UV.y;
		float reihe = step(0.165, quer);
		float zahl = max(1.0, floor(UV2.x / 0.165 + 0.5));
		vec2 q = vec2(UV.x / UV2.x * zahl + reihe * 0.5, reihe > 0.5 ? (quer - 0.165) / 0.155 : quer / 0.165);
		vec2 id = vec2(floor(q.x), reihe) + floor(seed * 255.0 + 0.5) * 3.0;
		vec2 f = fract(q);
		vec2 dm = min(f, 1.0 - f) * 0.16 + (vnoise(p * 34.0) - 0.5) * 0.010;
		float d = min(dm.x, dm.y);
		float ton = hash21(id);
		vec3 c = mat_farbe(p / 0.9 + ton * 5.0, M_ASPHALT);
		vec3 s = mat_flaeche(p / 0.9 + ton * 5.0, M_ASPHALT);
		vec3 stein = mix(vec3(0.095, 0.094, 0.093), vec3(0.24, 0.225, 0.2), ton * ton) * mix(vec3(1.0), c, 1.0);
		stein *= mix(vec3(1.0), mix(vec3(0.94, 0.98, 1.06), vec3(1.08, 1.0, 0.88), hash21(id + 7.0)), 0.8);
		stein *= mix(1.0, mix(0.62, 1.05, smoothstep(0.0, 0.045, d)), nah);        // gewölbte Köpfe
		float fuge = smoothstep(0.004, 0.012 + px, d);
		h = smoothstep(0.0, 0.03, d) * 0.008 + vnoise(p * 60.0) * 0.004 + vnoise(p * 150.0) * 0.0015 + (hash21(id + 11.0) - 0.5) * 0.002;
		stein *= mix(1.0, (0.78 + 0.44 * vnoise(p * 55.0)) * (1.0 - 0.45 * smoothstep(0.66, 0.82, vnoise(p * 400.0))), 1.0 - smoothstep(0.0012, 0.005, px));
		float sandig = smoothstep(0.35, 0.75, n1 * 0.6 + n2 * 0.4) * (1.0 - smoothstep(0.03, 0.2, quer));
		vec3 sand = mix(vec3(0.052, 0.047, 0.039), vec3(0.05, 0.062, 0.026), moos * smoothstep(0.4, 0.7, n2 * 0.6 + fein * 0.4));
		albedo = mix(sand, stein, mix(0.85, fuge, nah));
		// Sand und Laubstaub sammeln sich am Fuß des Bordsteins
		albedo = mix(albedo, vec3(0.07, 0.062, 0.05) * (0.7 + 0.6 * n2), max((1.0 - smoothstep(0.0, 0.05 + 0.09 * n1, quer)) * 0.75, sandig * 0.8));
		h *= 1.0 - 0.7 * sandig;
		rough = mix(0.95, 0.78, fuge);
		nrm = s.xy * 0.9 * nah + (vec2(hash21(id + 3.0), hash21(id + 5.0)) - 0.5) * 0.16 * nah;
		// Übergang: Der Asphalt läuft unregelmäßig in die äußere Reihe
		float kante = 0.328 - 0.13 * smoothstep(0.68, 0.9, vnoise(p * 0.9 + 11.0)) - 0.018 * vnoise(p * 13.0);
		if (quer > kante + 0.012 * (1.0 - fuge)) {
			discard;
		}
		albedo = mix(vec3(0.05, 0.048, 0.045), albedo, smoothstep(0.004, 0.02, kante - quer));        // Teernaht
	} else {
		albedo = mix(vec3(0.075, 0.07, 0.062), vec3(0.05, 0.062, 0.028), moos * n2) * (0.7 + 0.6 * n1);
		rough = 1.0;
	}
	float film = smoothstep(0.0, 0.75, wetness) * (0.8 + 0.2 * n1);
	albedo *= 1.0 - 0.36 * film;
	rough = mix(rough, 0.16 + 0.12 * n2, film);
	nrm *= 1.0 - 0.6 * film;
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = mix(0.35, 0.8, film);
	if (COLOR.r < 0.25 && UV2.x > 0.0) {
		NORMAL = mat_kippen(NORMAL, VERTEX, vec2(gran.x, -gran.y), neig * (1.0 - 0.5 * film));
	} else {
		NORMAL = relief(VERTEX, NORMAL, h * nah);
	}
	if (ng.y > 0.7 && UV2.x > 0.0 && COLOR.r > 0.25) {
		vec2 kipp = clamp(nrm, vec2(-0.6), vec2(0.6));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(kipp.x, 0.0, -kipp.y, 0.0)).xyz * 0.6);
	}
}
