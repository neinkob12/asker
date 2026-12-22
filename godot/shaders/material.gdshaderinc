// Materialien und Spiegelung der Grafikprobe (Auftrag 57, docs/grafik.md). Braucht `common.gdshaderinc` davor.
// Die Karten kommen aus tools/build_materials.py: `probe_farbe` ist ein Faktor um den Mittelwert MAT_MEAN (unsere Farbe bleibt die Farbe des
// Hauses), `probe_flaeche` trägt Normale (RG) und Rauheit (B). Alle Werte setzt `scripts/grafik_probe.gd`.
global uniform float probe_an;             // 0 = Bild wie vor Auftrag 57
global uniform vec4 probe_feld;            // Bereich der Probe: xmin, zmin, xmax, zmax
global uniform int probe_guete;            // 2 hoch, 1 mittel, 0 niedrig (Probe aus, alte Oberflächen)
global uniform float probe_nacht;
global uniform vec3 probe_zenit;           // Himmel oben und am Horizont (linear), für die Spiegelung in Scheiben und Lack
global uniform vec3 probe_horizont;
global uniform sampler2DArray probe_farbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray probe_flaeche : filter_linear_mipmap_anisotropic, repeat_enable;

const float MAT_MEAN = 0.35;
// Felder der Sammelbilder (gleiche Reihenfolge wie LAYERS in tools/build_materials.py)
const float M_PUTZ = 0.0;
const float M_PUTZ_RAU = 1.0;
const float M_PUTZ_ALT = 2.0;
const float M_KLINKER = 3.0;
const float M_KLINKER_HELL = 4.0;
const float M_KLINKER_ALT = 5.0;
const float M_QUADER = 6.0;
const float M_ASPHALT = 7.0;
const float M_ASPHALT_RISS = 8.0;
const float M_PFLASTER = 9.0;
const float M_PLATTEN = 10.0;
const float M_NATURSTEIN = 11.0;
const float M_SCHIEFER = 12.0;
const float M_ZIEGEL = 13.0;
const float M_HOLZ = 14.0;

float probe_maske(vec2 xz) {
	if (probe_guete == 0) {                  // niedrig: die alten, billigen Oberflächen
		return 0.0;
	}
	vec2 a = xz - probe_feld.xy;
	vec2 b = probe_feld.zw - xz;
	return probe_an * smoothstep(-5.0, 5.0, min(min(a.x, a.y), min(b.x, b.y)));
}

vec3 mat_farbe(vec2 uv, float layer) {
	vec3 c = texture(probe_farbe, vec3(uv, layer)).rgb / MAT_MEAN;
	return dot(c, c) < 100.0 ? c : vec3(1.0);        // Wände genau auf der Kante haben keine Ableitungen: NaN gibt sonst weiße Bälle
}

// xy = Neigung der Normalen, z = Rauheit
vec3 mat_flaeche(vec2 uv, float layer) {
	vec3 s = texture(probe_flaeche, vec3(uv, layer)).rgb;
	return dot(s, s) < 4.0 ? vec3(s.rg * 2.0 - 1.0, s.b) : vec3(0.0, 0.0, 0.9);
}

// Normale (Blickraum) um die Neigung `n` kippen; Richtungen aus den Ableitungen der Lage und der Flächenkoordinate `uv` (v nach oben).
// Durch das Vorzeichen der Determinante stimmt sie unabhängig davon, wie herum der Renderer y zählt.
vec3 mat_kippen(vec3 nrm, vec3 pos, vec2 uv, vec2 n) {
	vec3 dp1 = dFdx(pos);
	vec3 dp2 = dFdy(pos);
	vec2 du1 = dFdx(uv);
	vec2 du2 = dFdy(uv);
	vec3 p2 = cross(dp2, nrm);
	vec3 p1 = cross(nrm, dp1);
	float det = dot(dp1, p2);
	vec3 t = (p2 * du1.x + p1 * du2.x) * sign(det);
	vec3 b = (p2 * du1.y + p1 * du2.y) * sign(det);
	float len = max(dot(t, t), dot(b, b));
	// Fläche genau auf der Kante: keine brauchbaren Ableitungen (sonst NaN, und das Leuchten macht daraus einen weißen Ball)
	if (!(len > 1e-16 && len < 1e16)) {
		return nrm;
	}
	vec3 r = nrm + (t * n.x + b * n.y) * inversesqrt(len);
	float l2 = dot(r, r);
	return l2 > 0.01 && l2 < 100.0 ? r * inversesqrt(l2) : nrm;
}

// Was eine Scheibe oder Lack spiegelt: Himmel, davor die Häuserzeile gegenüber mit Fenstern, unten die Straße. `r` = Weltrichtung.
vec3 stadt_spiegel(vec3 r) {
	float az = atan(r.z, r.x) * 4.0;
	float haus = floor(az * 1.3);
	float h = 0.26 + 0.2 * hash11(haus + 40.0);
	vec3 himmel = mix(probe_horizont, probe_zenit, smoothstep(0.1, 0.9, r.y));
	float hell = dot(probe_horizont, vec3(0.3, 0.5, 0.2));
	vec3 wand = mix(vec3(0.42, 0.36, 0.31), vec3(0.6, 0.55, 0.48), hash11(haus)) * hell * 0.55;
	vec2 w = vec2(az * 7.0, r.y * 26.0);
	vec2 f = fract(w);
	float fenster = step(0.3, f.x) * step(f.x, 0.72) * step(0.25, f.y) * step(f.y, 0.75);
	float an = step(0.62, hash21(floor(w))) * probe_nacht;
	wand = mix(wand, mix(wand * 0.35, vec3(0.9, 0.58, 0.28) * 0.7, an), fenster);
	vec3 c = mix(wand, himmel, smoothstep(h - 0.012, h + 0.012, r.y));
	return mix(vec3(0.3, 0.29, 0.28) * hell * 0.6, c, smoothstep(-0.03, 0.03, r.y));
}

float schlick(float f0, float cosv) {
	float a = 1.0 - clamp(cosv, 0.0, 1.0);
	return f0 + (1.0 - f0) * a * a * a * a * a;
}
