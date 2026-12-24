// Was sich am Vorzeige-Platz in Scheiben spiegelt (Auftrag 68): ein Rundbild des Platzes selbst (tools/platz/build_rundum.py), Feld 0 Tag, 1 Nacht, 2 und 3 dasselbe aus der Severinstraße.
// Die Lage der Scheibe verschiebt das Bild, damit beim Vorbeigehen Häuser und Bäume wandern. Braucht material und platz davor.
global uniform sampler2DArray platz_rundum : source_color, filter_linear_mipmap, repeat_enable;

vec3 platz_spiegel(vec3 r, vec3 ort, float unscharf) {
	float m = platz_maske(ort);
	vec3 alt = m < 0.999 ? stadt_spiegel(r) : vec3(0.0);
	if (m < 0.001) {
		return alt;
	}
	bool gasse = ort.z < -26.0 && abs(ort.x + 28.0) < 28.0;             // enge Straße hinter der Torburg: eigenes Rundbild, Wände viel näher
	vec3 d = gasse ? normalize(r * 9.0 + (ort - vec3(-28.0, 3.0, -62.0)) * vec3(0.45, 0.7, 0.05))
			: normalize(r * 55.0 + (ort - vec3(-3.0, 4.0, 18.0)) * vec3(0.55, 0.8, 0.55));
	float feld = gasse ? 2.0 : 0.0;
	vec2 uv = vec2(atan(d.z, d.x) / 6.2831853 + 0.5, 0.5 - asin(clamp(d.y, -1.0, 1.0)) / 3.14159265);
	vec3 tag = textureLod(platz_rundum, vec3(uv, feld), unscharf).rgb;
	vec3 nacht = textureLod(platz_rundum, vec3(uv, feld + 1.0), unscharf).rgb;
	float hell = dot(probe_horizont, vec3(0.3, 0.5, 0.2));
	vec3 ton = probe_horizont / max(hell, 0.001);
	vec3 c = mix(tag * mix(vec3(1.0), ton, 0.35) * hell * 2.4, nacht * 0.9, probe_nacht);
	return mix(alt, c, m);
}
