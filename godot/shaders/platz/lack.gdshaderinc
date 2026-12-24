// Autolack am Vorzeige-Platz (Auftrag 68, docs/platz/natur.md): Grundlack mit Metallflocken, darüber glatter Klarlack mit leichter Orangenhaut.
// Braucht vorher `common`, `material`, `tropfen` (für `wetter_nass`) und `platz`.

#include "spiegel.gdshaderinc"

// Weiß, Schwarz und kräftige Farben sind oft Unilack, graue und gedämpfte fast immer Metallic.
float lack_sorte(vec3 farbe) {
	float hi = max(farbe.r, max(farbe.g, farbe.b));
	float lo = min(farbe.r, min(farbe.g, farbe.b));
	float satt = (hi - lo) / max(hi, 0.001);
	return hi > 0.62 ? 0.45 : (satt > 0.80 && hi > 0.30 ? 0.35 : 1.0);
}

// Spiegelbild der Umgebung ohne Raster: weicher Himmel mit hellem Horizont, davor eine Häuserzeile aus Sonnen- und Schattenseiten mit Dachkante,
// ein paar Baumkronen, unten die Straße. `r` Weltrichtung, `weich` 0 scharf bis 1 matt.
vec3 strasse_gerechnet(vec3 r, float weich) {
	float az = atan(r.z, r.x) * 5.0;
	float hell = dot(probe_horizont, vec3(0.3, 0.5, 0.2));
	float haus = floor(az);
	float in_haus = fract(az);
	float grenze = smoothstep(0.0, 0.03 + 0.2 * weich, in_haus) * smoothstep(1.0, 0.97 - 0.2 * weich, in_haus);
	float h0 = 0.24 + 0.16 * hash11(haus + 40.0);
	float baum = smoothstep(0.55, 0.75, vnoise(vec2(az * 1.7 + 9.0, 3.0))) * (0.20 + 0.10 * vnoise(vec2(az * 14.0, r.y * 30.0)));
	float kante = 0.02 + 0.10 * weich;
	float ton = hash11(haus + 3.0);
	vec3 wand = mix(vec3(0.30, 0.25, 0.21), vec3(0.62, 0.57, 0.50), ton * ton) * hell * 0.60;
	wand *= mix(0.80, 1.0, smoothstep(0.0, h0, r.y)) * mix(0.75, 1.0, grenze);
	float stock = 0.5 + 0.5 * sin(r.y * 62.0);
	float achse = 0.5 + 0.5 * sin(az * 38.0);
	float fenster = smoothstep(0.55, 0.80, stock * achse) * (1.0 - weich);
	wand = mix(wand, mix(wand * 0.55, vec3(0.9, 0.58, 0.28) * 0.6, step(0.6, hash21(floor(vec2(az * 6.05, r.y * 9.87)))) * probe_nacht), fenster * 0.75);
	vec3 himmel = mix(probe_horizont * 1.05, probe_zenit, smoothstep(0.05, 0.85, r.y));
	himmel = mix(himmel, vec3(dot(himmel, vec3(0.3, 0.5, 0.2))), 0.40);                       // echter Himmel ist heller und blasser als sein Farbwert
	vec3 c = mix(wand, himmel, smoothstep(h0 - kante, h0 + kante, r.y));
	c = mix(c, vec3(0.07, 0.10, 0.045) * hell * 1.2, (1.0 - smoothstep(baum + 0.10 - kante, baum + 0.10 + kante, r.y)) * step(0.02, baum));
	vec3 strasse = vec3(0.24, 0.235, 0.23) * hell * 0.65;
	return mix(strasse, c, smoothstep(-0.02 - 0.06 * weich, 0.02 + 0.06 * weich, r.y));
}

// Was sich in einem Auto spiegelt: am Vorzeige-Platz das Rundbild des Platzes selbst (`spiegel.gdshaderinc`), sonst die gerechnete Straße.
vec3 auto_spiegel(vec3 r, vec3 ort, float weich) {
	float m = platz_maske(ort);
	// Enge Rundungen drängen viel Umgebung auf wenige Pixel: dort unscharf, sonst rauscht es
	weich = max(weich, clamp(log2(max(length(dFdx(r)), length(dFdy(r))) * 326.0 + 1e-4) / 7.0, 0.0, 1.0));
	vec3 c = m > 0.001 ? platz_spiegel(r, ort, weich * 7.0) : vec3(0.0);
	return m < 0.999 ? mix(strasse_gerechnet(r, weich), c, m) : c;
}

// Flocken: je Zelle eine eigene kleine Neigung, in drei Ebenen gelegt (`p` in Metern am Auto)
vec3 lack_flocken(vec3 p, vec3 dir, float fein) {
	vec3 a = abs(dir);
	vec2 q = a.y > max(a.x, a.z) ? p.xz : (a.x > a.z ? p.zy : p.xy);
	vec2 g = q * 1150.0;
	vec2 z = floor(g);
	float h = hash21(z);
	return (vec3(h, hash21(z + 17.3), hash21(z.yx + 41.0)) - 0.5) * step(0.55, h) * fein;
}

void platz_lack(vec3 farbe, float sorte, float frei, vec3 teil, vec3 welt, float dreck, float heil, vec3 n, vec3 view, mat4 inv_view, mat4 zu_blick, float weit,
		inout vec3 albedo, inout float metallic, inout float roughness, inout float specular, inout float coat, inout float coat_rough, inout vec3 emission, inout vec3 normal, inout float ao) {
	float v = clamp(dot(n, view), 0.0, 1.0);
	float nah = 1.0 - smoothstep(1.0, 3.6, weit);
	float fleck = 0.35 + 0.5 * vnoise(welt.xz * 3.0 + welt.y * 5.0);
	// Straßenstaub: unten an Schwellern und hinter den Rädern, dünner Film auf allem, was waagerecht liegt
	vec3 hoch = (inv_view * vec4(n, 0.0)).xyz;
	float unten = 1.0 - smoothstep(0.16, 0.42 + 0.35 * dreck, teil.y);
	float film = clamp(dreck - 0.1, 0.0, 1.0);
	float staub = clamp(unten * fleck * (0.35 + 1.1 * film) + film * 0.16 * fleck * (0.5 + 0.5 * max(hoch.y, 0.0)), 0.0, 1.0) * (1.0 - 0.65 * wetter_nass);
	// Weiß aus der Dose ist kein Papierweiß; sonst brennt es in der Sonne aus
	farbe *= mix(1.0, 0.66, smoothstep(0.40, 0.80, min(farbe.r, min(farbe.g, farbe.b))));
	// Flip-Flop: Metallic wird zur Kante hin dunkler, die Farbe satter
	vec3 grund = mix(farbe, farbe * mix(vec3(0.70), vec3(1.15), pow(v, 1.4)), sorte);
	grund = mix(grund, vec3(0.155, 0.140, 0.120) * (1.0 - 0.4 * wetter_nass), staub * 0.75);
	albedo = grund;
	metallic = 0.62 * sorte * (1.0 - staub);
	roughness = mix(mix(0.46, 0.38, sorte), 0.85, staub);
	specular = 0.5;
	coat = heil > 0.5 ? 1.0 - 0.92 * staub : 0.4 * heil;
	coat_rough = mix(0.022, 0.22, clamp(film * 0.35 * fleck + staub, 0.0, 1.0));
	// Straßenschlucht: Oben sieht das Blech den Himmel, die Flanke zur Hälfte Hauswand und Asphalt, unter der Schulterlinie fast nur noch die Straße
	ao = frei * mix(0.40, 1.0, smoothstep(-0.35, 0.75, hoch.y));
	// Klarlack spiegelt Himmel und Häuserzeile
	float welle = nah * 0.0016;
	vec3 haut = vec3(vnoise(teil.zy * 210.0) - 0.5, vnoise(teil.xz * 210.0 + 7.0) - 0.5, vnoise(teil.xy * 210.0 + 3.0) - 0.5) * welle;
	vec3 r = normalize((inv_view * vec4(reflect(-view, normalize(n + haut)), 0.0)).xyz);
	// Nicht stärker als echter Klarlack: Die Reflexionssonden spiegeln schon mit, mehr sieht nach Chrom aus
	float f = (0.045 + 0.955 * pow(1.0 - v, 5.0)) * coat;
	albedo *= 1.0 - 0.6 * f;
	emission = auto_spiegel(r, welt, 0.14) * f * (0.35 + 0.65 * frei) * smoothstep(0.0, 0.35, frei);
	// Flocken verschieben nur die Normale des Grundlacks; der Klarlack rechnet mit der glatten
	if (sorte > 0.1 && nah > 0.02) {
		vec3 fl = lack_flocken(teil, hoch, sorte * nah * 0.10 * (1.0 - staub));
		normal = normalize(n + (zu_blick * vec4(fl, 0.0)).xyz);
	}
}
