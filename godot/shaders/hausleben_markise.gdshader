// Bewegliche Markise (Auftrag 69, scripts/hausleben/markisen.gd, docs/hausleben.md). Ein Netz je Markise, alles bewegt der Vertex-Shader aus `weg` (0 = eingerollt,
// 1 = ganz draußen): Tuch mit Durchhang und Wind, Volant mit Schrift, Ausfallrohr, Gelenkarme mit zwei Gliedern.
//   CUSTOM0.x  Teil: 0 fest, 1 Tuch (UV = Meter längs, 0..1 von der Rolle zum Rohr), 2 Volant (Tiefe unter dem Rohr = -VERTEX.y), 3 Rohr, 4/5 Oberarm und Unterarm
//   CUSTOM0.y  Gehrung: so viele Meter wandert die Ecke bei voller Ausfahrt nach außen (Eckläden); bei Armen die Schulter (x)
//   CUSTOM0.z  Arme: Seite, zu der der Ellbogen ausweicht (-1, 1)     CUSTOM0.w  Arme: Länge eines Glieds
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, skip_vertex_transform;

#include "common.gdshaderinc"

global uniform vec3 wind;
global uniform float wetter_regen;
global uniform float probe_nacht;

uniform vec3 farbe_a : source_color = vec3(0.2, 0.3, 0.2);
uniform vec3 farbe_b : source_color = vec3(0.9);
uniform vec3 farbe_c : source_color = vec3(0.9);
uniform float farben = 1.0;                  // 1 bis 3
uniform float streifen = 1.0;                // Anzahl über die Breite
uniform vec2 breite = vec2(-2.0, 2.0);
uniform float bogen = 0.0;                   // 1 = Volant unten in Bögen geschnitten
uniform float volant_glatt = 0.0;            // 1 = Volant einfarbig, damit man den Schriftzug auf gestreiftem Tuch lesen kann
uniform float alter = 0.3;                   // 0 neu bis 1 ausgeblichen und angeschmutzt
uniform float samen = 0.0;

instance uniform float weg = 1.0;
instance uniform float schwung = 0.0;        // Ruck beim Anfahren und Anhalten
instance uniform float wasser = 0.0;         // Regenwasser, das im Tuch steht
instance uniform float offen = 1.0;          // brennt im Laden Licht?
instance uniform vec4 loch_a = vec4(0.0);    // je Loch: Meter längs, Meter ab Rohr, Radius
instance uniform vec4 loch_b = vec4(0.0);
instance uniform vec4 loch_c = vec4(0.0);
instance uniform vec4 loch_d = vec4(0.0);

const vec3 ROLLE = vec3(0.0, 2.77, 0.33);    // Mitte der Tuchrolle (y, z)
const vec2 RICHTUNG = vec2(-0.3652, 0.9309); // vom Kasten zum Rohr (y, z), wie die alte Markise geneigt
const float LANG = 1.36;                     // Tuchlänge ganz draußen
const float KURZ = 0.055;                    // so weit steht das Rohr eingefahren vor der Rolle

varying float v_teil;
varying float v_quer;
varying float v_lang;                        // Tuch: Meter ab Rohr (läuft mit dem Tuch), Volant: Tiefe
varying vec3 v_farbe;
varying float v_falte;
varying vec3 v_oben;

float laenge() {
	return KURZ + (LANG - KURZ) * weg;
}

vec3 tuch(float x, float v, float ecke) {
	float s = laenge() * v;
	float bauch = 4.0 * v * (1.0 - v);
	float w = clamp(wind.z, 0.0, 1.0);
	float boe = 0.6 + 0.4 * sin(TIME * 0.83 + samen * 5.0) * sin(TIME * 0.37 + samen);
	float hang = 0.018 + 0.05 * abs(schwung) + 0.03 * (1.0 - weg) + wasser * 0.10 * (0.55 + 0.45 * cos(x * 3.1 + samen));
	float flattern = w * boe * (0.030 * sin(x * 1.9 - TIME * 4.3 + samen) + 0.016 * sin(x * 4.7 + v * 5.0 - TIME * 7.9)) * (1.0 - 0.6 * wasser);
	float hoch = w * boe * 0.05 * (1.0 - wasser);        // Wind greift darunter
	float tief = (-hang + hoch + flattern) * bauch * weg;
	vec3 p = vec3(x + ecke * v * weg, ROLLE.y + RICHTUNG.x * s, ROLLE.z + RICHTUNG.y * s);
	return p + vec3(0.0, RICHTUNG.y, -RICHTUNG.x) * tief;
}

void vertex() {
	float teil = CUSTOM0.x;
	v_teil = teil;
	v_farbe = COLOR.rgb;
	v_quer = UV.x;
	v_falte = 0.0;
	v_lang = 0.0;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	float s = laenge();
	float ruck = schwung * 0.02;
	vec3 rohr = vec3(0.0, ROLLE.y + RICHTUNG.x * s + ruck, ROLLE.z + RICHTUNG.y * s);
	if (teil > 0.5 && teil < 1.5) {
		p = tuch(VERTEX.x, UV.y, CUSTOM0.y);
		vec3 dx = tuch(VERTEX.x + 0.05, UV.y, CUSTOM0.y) - tuch(VERTEX.x - 0.05, UV.y, CUSTOM0.y);
		vec3 dv = tuch(VERTEX.x, min(UV.y + 0.04, 1.0), CUSTOM0.y) - tuch(VERTEX.x, max(UV.y - 0.04, 0.0), CUSTOM0.y);
		p.y += ruck * UV.y;
		n = normalize(cross(dv, dx));
		v_lang = (1.0 - UV.y) * s;
	} else if (teil > 1.5 && teil < 2.5) {
		float tief = -VERTEX.y;
		float w = clamp(wind.z, 0.0, 1.0);
		float boe = 0.6 + 0.4 * sin(TIME * 0.83 + samen * 5.0) * sin(TIME * 0.37 + samen);
		float a = w * boe * (0.55 + 0.45 * sin(VERTEX.x * 2.3 - TIME * 5.1 + samen)) + 0.10 * w * sin(VERTEX.x * 7.0 - TIME * 9.7) + schwung * 0.9 + 0.02 * sin(TIME * 0.9 + VERTEX.x);
		a *= 1.0 - 0.55 * max(wasser, wetter_regen * 0.7);
		float falte = 0.007 * sin(VERTEX.x * 15.0 + samen);
		p = rohr + vec3(VERTEX.x + CUSTOM0.y * weg, -cos(a) * tief, sin(a) * tief + falte * tief * 5.0 + 0.022 + VERTEX.z);
		n = normalize(vec3(-0.105 * cos(VERTEX.x * 15.0 + samen) * tief * 5.0, sin(a), cos(a)));
		v_lang = tief;
	} else if (teil > 2.5 && teil < 3.5) {
		p = rohr + vec3(VERTEX.x + CUSTOM0.y * weg, VERTEX.y, VERTEX.z);
	} else if (teil > 3.5) {
		// Schulter an der Wand, Hand am Rohr, der Ellbogen weicht längs der Wand aus
		vec3 schulter = vec3(CUSTOM0.y, ROLLE.y - 0.085, ROLLE.z - 0.01);
		vec3 hand = vec3(CUSTOM0.y + CUSTOM0.z * 0.03, rohr.y - 0.035, rohr.z - 0.012);
		vec3 zur = hand - schulter;
		float d = length(zur);
		float l = CUSTOM0.w;
		float aus = sqrt(max(l * l - d * d * 0.25, 0.0));
		vec3 ell = schulter + zur * 0.5 + vec3(CUSTOM0.z * aus, 0.0, 0.0);
		vec3 von = teil < 4.5 ? schulter : ell;
		vec3 nach = teil < 4.5 ? ell : hand;
		vec3 ax = normalize(nach - von);
		vec3 hochk = normalize(cross(ax, normalize(vec3(CUSTOM0.z * 0.001, 0.3652, 0.9309))));
		hochk *= hochk.y < 0.0 ? -1.0 : 1.0;
		vec3 q = cross(ax, hochk);
		p = von + ax * VERTEX.x + hochk * VERTEX.y + q * VERTEX.z;
		n = normalize(ax * NORMAL.x + hochk * NORMAL.y + q * NORMAL.z);
	}
	v_oben = normalize(MODEL_NORMAL_MATRIX * n);
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * n);
}

void stanzen(vec4 l, inout float rand) {
	if (l.z > 0.0) {
		vec2 q = vec2(v_quer, v_lang) - l.xy;
		float r = l.z * (1.0 + 0.35 * sin(atan(q.y, q.x) * 5.0 + l.x * 40.0));
		float d = length(q);
		if (d < r) {
			discard;
		}
		rand = max(rand, 1.0 - smoothstep(r, r * 2.2, d));
	}
}

void fragment() {
	vec3 c = v_farbe;
	bool stoff = v_teil > 0.5 && v_teil < 2.5;
	float rauh = 0.42;
	float metall = 0.55;
	vec3 licht = vec3(0.0);
	if (stoff) {
		metall = 0.0;
		rauh = 0.93;
		bool volant = v_teil > 1.5;
		if (volant && bogen > 0.5 && v_lang > 0.19 + 0.032 * abs(sin(v_quer * PI / 0.24))) {
			discard;
		}
		if (COLOR.a > 0.5) {                                           // Tuch, nicht Schrift (die bringt ihre Farbe mit)
			float u = (v_quer - breite.x) / (breite.y - breite.x);
			float k = volant && volant_glatt > 0.5 ? 0.0 : mod(floor(clamp(u, 0.0, 0.9999) * streifen), farben);
			c = k < 0.5 ? farbe_a : (k < 1.5 ? farbe_b : farbe_c);
			// Bahnen: alle 1,2 m eine doppelt gelegte Naht, unten am Volant das Einfassband
			float bahn = abs(fract((v_quer - breite.x) / 1.2 + 0.5) - 0.5) * 1.2;
			float px = max(fwidth(v_quer), 0.0005);
			c *= 1.0 - 0.13 * (1.0 - smoothstep(0.010, 0.010 + px * 1.5, bahn));
			if (volant) {
				float unten = bogen > 0.5 ? 0.19 + 0.032 * abs(sin(v_quer * PI / 0.24)) : 0.205;
				c = mix(c, c * 0.62, smoothstep(unten - 0.016, unten - 0.013, v_lang));
				c *= 0.96;
			}
		}
		// Gewebe aus der Nähe, Schmutzfahnen und ausgeblichene Stellen aus der Ferne
		float nah = 1.0 - smoothstep(0.0004, 0.0011, max(fwidth(v_quer), fwidth(v_lang)));
		c *= 1.0 + nah * 0.10 * (sin(v_quer * 1900.0) * sin(v_lang * 1900.0));
		float fahne = vnoise(vec2(v_quer * 3.0 + samen, v_lang * 0.9)) * vnoise(vec2(v_quer * 11.0, v_lang * 1.7 + samen));
		c = mix(c, vec3(0.25, 0.25, 0.22), alter * 0.30 * smoothstep(0.25, 0.75, fahne) * (volant ? 0.5 : smoothstep(0.1, 1.1, v_lang)));
		c = mix(c, vec3(dot(c, vec3(0.33))) * 1.15, alter * 0.16);
		float rand = 0.0;
		if (!volant) {
			stanzen(loch_a, rand);
			stanzen(loch_b, rand);
			stanzen(loch_c, rand);
			stanzen(loch_d, rand);
		}
		c = mix(c, vec3(0.06), rand * 0.7);
		float nass = clamp(max(wasser, wetter_regen * 1.4), 0.0, 1.0);
		c *= 1.0 - 0.42 * nass;
		rauh = mix(rauh, 0.55, nass);
		BACKLIGHT = c * mix(0.62, 0.35, nass);
		vec3 blick = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		float darunter = volant ? 0.0 : smoothstep(0.02, -0.12, dot(normalize(v_oben), blick) * sign(v_oben.y));
		licht = c * vec3(1.0, 0.74, 0.46) * probe_nacht * offen * (darunter * 0.95 + (volant ? 0.05 : 0.10));
	}
	ALBEDO = c;
	ROUGHNESS = rauh;
	METALLIC = metall;
	SPECULAR = stoff ? 0.15 : 0.5;
	EMISSION = licht;
	if (dot(NORMAL, VIEW) < 0.0) {
		NORMAL = -NORMAL;
	}
}
