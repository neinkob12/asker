// Kaputte Autoscheibe (Auftrag 63, `car_glass.gd`). Die Fläche bleibt immer deckend: Wo Glas fehlt, zeichnet der Shader den Innenraum selbst
// (Strahl gegen ein paar Kästen: Sitze, Armaturenbrett, Lenkrad, Türen, Himmel, gegenüberliegende Fenster). So sieht man nie durch das Auto.
//   UV  = Ort auf der Scheibe in Metern, UV2.x = Nummer der Scheibe
//   hits[i]  = Ort (xy, m), Reichweite der Risse (z, m), Scheibe (w, +0,5 = Einschuss)
//   cap_a/cap_b = Leute im Wagen als Kapseln (Auftrag 67, `car_occupant.gd`): Enden (xyz), cap_a.w Radius, cap_b.w Person * 8 + Sorte
//   see = so weit sieht man durch heiles Glas hinein (nur nahe Autos des Verkehrs), spat[i] = Blut innen an der Scheibe
//   panes[k] = x: 0 heil/gerissen, 1 krümelig (Einscheibenglas), 2 heraus, y: 1 = Verbundglas (Frontscheibe), z: Würfelzahl
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"
#include "nassglas.gdshaderinc"

uniform vec4 hits[16];
uniform int hit_count = 0;
uniform vec4 panes[20];
uniform vec3 cab_min = vec3(-0.75, 0.35, -1.0);
uniform vec3 cab_max = vec3(0.75, 1.4, 1.6);
uniform float belt = 0.95;
uniform float bench = 1.0;
uniform vec3 seat = vec3(0.32, 1.2, 0.1);        // Kopf eines Sitzenden vorn: Abstand von der Mitte, Höhe, Länge
uniform vec2 rear = vec2(1.2, 1.1);              // dasselbe hinten: Höhe, Länge
uniform float see = 0.0;
uniform vec4 spat[8];
uniform int spat_count = 0;
uniform int people = 0;
uniform vec4 ball[4];                            // Hüllkugel je Person
uniform vec4 span[4];                            // Kapseln von x bis y
uniform vec4 cap_a[60];
uniform vec4 cap_b[60];
uniform vec3 col_skin[4];                        // Farben linear
uniform vec3 col_hair[4];
uniform vec3 col_top[4];
uniform vec3 col_legs[4];
uniform vec4 face[4];                            // Blickrichtung, w = 1: Augen zu
uniform vec4 wound[8];                           // Ort und Größe
uniform int wound_count = 0;

instance uniform float blatt : instance_index(2) = 0.0;     // 1 = Scheibe einer offenen Tür: dahinter sitzt niemand

varying vec3 v_local;
varying vec3 v_normal;
varying flat float v_schmutz;
varying flat float v_an;
varying flat float v_blatt;
varying vec3 v_eye;
varying flat int v_pane;

const vec3 MILCH = vec3(0.62, 0.70, 0.70);

void vertex() {
	v_local = VERTEX;
	v_normal = NORMAL;
	v_schmutz = schmutz;
	v_an = wischen;
	v_blatt = blatt;
	v_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	v_pane = int(UV2.x + 0.5);
}

// Kasten von außen: nächster Treffer vor `best`
void kasten(vec3 ro, vec3 rd, vec3 a, vec3 b, vec3 col, inout float best, inout vec3 n, inout vec3 c) {
	vec3 inv = 1.0 / rd;
	vec3 t0 = (a - ro) * inv;
	vec3 t1 = (b - ro) * inv;
	vec3 lo = min(t0, t1);
	vec3 hi = max(t0, t1);
	float tn = max(lo.x, max(lo.y, lo.z));
	float tf = min(hi.x, min(hi.y, hi.z));
	if (tn < tf && tn > 0.0 && tn < best) {
		best = tn;
		n = -sign(rd) * step(vec3(tn - 1e-5), lo);
		c = col;
	}
}

// Kapsel von außen: Abstand oder -1 (`rd` hat Länge 1)
float kapsel(vec3 ro, vec3 rd, vec3 pa, vec3 pb, float r) {
	vec3 ba = pb - pa;
	vec3 oa = ro - pa;
	float baba = dot(ba, ba);
	float bard = dot(ba, rd);
	float baoa = dot(ba, oa);
	float rdoa = dot(rd, oa);
	float oaoa = dot(oa, oa);
	float a = baba - bard * bard;
	float b = baba * rdoa - baoa * bard;
	float c = baba * oaoa - baoa * baoa - r * r * baba;
	float h = b * b - a * c;
	if (h < 0.0) {
		return -1.0;
	}
	float t = (-b - sqrt(h)) / max(a, 1e-6);
	float y = baoa + t * bard;
	if (y > 0.0 && y < baba) {
		return t;
	}
	vec3 oc = y <= 0.0 ? oa : ro - pb;
	b = dot(rd, oc);
	h = b * b - (dot(oc, oc) - r * r);
	return h > 0.0 ? -b - sqrt(h) : -1.0;
}

// Die Leute im Wagen
void leute(vec3 ro, vec3 rd, inout float best, inout vec3 n, inout vec3 c) {
	for (int p = 0; p < people; p++) {
		vec3 oc = ro - ball[p].xyz;
		float b = dot(oc, rd);
		float h = b * b - dot(oc, oc) + ball[p].w * ball[p].w;
		if (h < 0.0 || -b - sqrt(h) > best) {
			continue;
		}
		int hit = -1;
		for (int i = int(span[p].x); i < int(span[p].y); i++) {
			float t = kapsel(ro, rd, cap_a[i].xyz, cap_b[i].xyz, cap_a[i].w);
			if (t > 0.0 && t < best) {
				best = t;
				hit = i;
			}
		}
		if (hit < 0) {
			continue;
		}
		vec3 at = ro + rd * best;
		vec3 a = cap_a[hit].xyz;
		vec3 ba = cap_b[hit].xyz - a;
		n = normalize(at - a - ba * clamp(dot(at - a, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0));
		int sorte = int(cap_b[hit].w + 0.5) - p * 8;
		c = sorte == 1 ? col_top[p] : (sorte == 2 ? col_legs[p] : col_skin[p]);
		if (sorte == 3) {
			vec3 vorn = face[p].xyz;
			vec3 hoch = normalize(ba);
			vec3 q = normalize(at - (a + ba * 0.5));
			float z = dot(q, vorn);
			float y = dot(q, hoch);
			float x = abs(dot(q, cross(vorn, hoch)));
			c = mix(c, col_hair[p], smoothstep(0.10, 0.16, y - z * 0.9));                       // Haar: oben und hinten
			float auge = face[p].w > 0.5 ? 0.030 : 0.075;
			float augen = step(0.0, z) * smoothstep(1.0, 0.7, length(vec2((x - 0.36) / 0.13, (y - 0.12) / auge)));
			float brauen = step(0.0, z) * smoothstep(1.0, 0.8, length(vec2((x - 0.36) / 0.17, (y - 0.29) / 0.04)));
			float mund = step(0.0, z) * smoothstep(1.0, 0.7, length(vec2(x / 0.22, (y + 0.52) / 0.05)));
			c = mix(c, vec3(0.03), max(augen, brauen * 0.8));
			c = mix(c, col_skin[p] * vec3(0.55, 0.25, 0.25), mund);
		}
		for (int k = 0; k < wound_count; k++) {
			float d = length(at - wound[k].xyz) + (vnoise(at.xy * 60.0 + at.z * 37.0) - 0.5) * wound[k].w * 0.7;
			c = mix(c, vec3(0.16, 0.004, 0.006), smoothstep(wound[k].w, wound[k].w * 0.75, d));
		}
	}
}

// Innenraum entlang des Strahls: Farbe (rgb) und Normale
vec3 innen(vec3 ro, vec3 rd, out vec3 n) {
	rd += vec3(1e-5);
	vec3 inv = 1.0 / rd;
	vec3 far = max((cab_min - ro) * inv, (cab_max - ro) * inv);
	float t = min(far.x, min(far.y, far.z));
	t = max(t, 0.02);
	n = -sign(rd) * step(far, vec3(t + 1e-5));
	n = dot(n, n) < 0.5 ? vec3(0.0, 1.0, 0.0) : normalize(n);
	vec3 p = ro + rd * t;
	vec3 c = vec3(0.075, 0.075, 0.08);                                   // Türverkleidung
	if (abs(n.y) > 0.5) {
		c = n.y > 0.0 ? vec3(0.03) : vec3(0.26, 0.26, 0.25);             // Boden, Himmel
	} else if (p.y > belt + 0.03 && p.y < cab_max.y - 0.07) {
		float saeule = abs(n.x) > 0.5 ? step(0.05, abs(fract((p.z - cab_min.z) / 0.95 + 0.35) - 0.5)) : 1.0;
		c = mix(c, vec3(0.36, 0.42, 0.46), saeule);                      // Fenster gegenüber: draußen ist es heller
		n = saeule > 0.5 ? vec3(0.0, 1.0, 0.0) : n;
	}
	float w = cab_max.x;
	float z0 = cab_min.z;
	float boden = cab_min.y;
	float best = t;
	vec3 stoff = vec3(0.10, 0.105, 0.115);
	vec3 rand = vec3(0.055, 0.057, 0.063);
	kasten(ro, rd, vec3(-w, boden, z0 - 0.2), vec3(w, belt - 0.05, z0 + 0.62), vec3(0.055, 0.056, 0.06), best, n, c);          // Armaturenbrett
	kasten(ro, rd, vec3(-0.12, boden, z0 + 0.5), vec3(0.12, belt - 0.32, z0 + 1.5), rand, best, n, c);                        // Mittelkonsole
	for (int s = 0; s < 2; s++) {
		float x = s == 0 ? -seat.x : seat.x;
		float h = 0.33 * w;
		kasten(ro, rd, vec3(x - h, boden + 0.12, seat.z - 0.34), vec3(x + h, seat.y - 0.74, seat.z + 0.2), stoff, best, n, c);
		kasten(ro, rd, vec3(x - h, boden + 0.12, seat.z + 0.16), vec3(x + h, seat.y - 0.14, seat.z + 0.31), stoff, best, n, c);
		kasten(ro, rd, vec3(x - 0.13, seat.y - 0.11, seat.z + 0.19), vec3(x + 0.13, seat.y + 0.06, seat.z + 0.29), rand, best, n, c);
	}
	if (bench > 0.5) {
		kasten(ro, rd, vec3(-w, boden + 0.1, rear.y - 0.32), vec3(w, rear.x - 0.70, rear.y + 0.3), stoff, best, n, c);
		kasten(ro, rd, vec3(-w, boden + 0.1, rear.y + 0.16), vec3(w, rear.x - 0.12, rear.y + 0.32), stoff, best, n, c);
	}
	// Lenkrad: Ring in einer schrägen Ebene vor dem Fahrer (links)
	vec3 rc = vec3(-seat.x, belt - 0.08, z0 + 0.80);
	vec3 rn = normalize(vec3(0.0, 0.42, 1.0));
	float tr = dot(rc - ro, rn) / dot(rd, rn);
	if (tr > 0.0 && tr < best) {
		vec3 q = ro + rd * tr - rc;
		float r = length(q);
		if (abs(r - 0.18) < 0.014 || (r < 0.18 && abs(q.x) + abs(q.y) * 0.2 < 0.03 && q.y < 0.0) || (r < 0.17 && abs(q.y) < 0.018)) {
			best = tr;
			c = vec3(0.045);
			n = rn * -sign(dot(rd, rn));
		}
	}
	leute(ro, rd, best, n, c);
	return c * mix(1.0, 0.55, clamp(best / 2.6, 0.0, 1.0));
}

// Sprünge um einen Treffer. x = Riss, y = milchig, z = Loch, w = Helligkeit der Scherbe
vec4 spruenge(vec2 p, float reach, float seed, bool schuss, bool offen, float px) {
	float r = length(p);
	if (r > reach * 1.3) {
		return vec4(0.0);
	}
	float n = schuss ? 13.0 : 19.0;
	float ang = (atan(p.y, p.x) / TAU + 0.5) * n;
	float i = floor(ang);
	float h1 = hash21(vec2(i, seed));
	float mitte = i + 0.5 + (h1 - 0.5) * 0.5 + (vnoise(vec2(r * 11.0, i * 7.0 + seed)) - 0.5) * 0.42;
	float lang = reach * (0.35 + 0.9 * hash21(vec2(i + 31.0, seed)));
	float bogen = r * TAU / n;                                             // Meter je Feld in diesem Abstand
	float w = mix(0.0020, 0.0008, clamp(r / reach, 0.0, 1.0));
	float strahl = smoothstep(w + px, w, abs(ang - mitte) * bogen) * smoothstep(lang, lang * 0.8, r) * clamp(w * 2.4 / px, 0.10, 1.0);
	// Ringe: gerade Stücke zwischen zwei Strahlen
	float s = ang > mitte ? i : i - 1.0;
	s = mod(s + n, n);
	float gerade = r * cos((ang - (ang > mitte ? i : i - 1.0) - 1.0) * TAU / n);
	float q = log(max(gerade, 0.002) / 0.014) / log(1.5);
	float k = floor(q);
	float hs = hash21(vec2(k + 3.0, s + seed));
	float lage = 0.5 + (hs - 0.5) * 0.7;
	float weg = abs(q - k - lage) * gerade * log(1.5);
	float ring = q < 0.0 ? 0.0 : smoothstep(w + px, w, weg) * step(hs, 0.92 - 0.75 * r / reach) * clamp(w * 2.4 / px, 0.10, 1.0);
	float scherbe = hash21(vec2(s + 11.0, k + step(lage, q - k) + seed));
	float nah = 1.0 - smoothstep(0.0, reach, r);
	float koernig = vnoise(p * 420.0 + seed) * 0.6 + vnoise(p * 160.0) * 0.4;
	float kern = schuss ? 0.030 : 0.055;
	float milch = smoothstep(kern * (0.6 + 0.9 * koernig), kern * 0.35, r) * 0.9 + nah * nah * 0.16 * scherbe;
	float loch = 0.0;
	if (schuss) {
		loch = 1.0 - smoothstep(0.0, px, r - 0.0095 - 0.004 * vnoise(vec2(ang * 1.5, seed)));
	} else if (offen) {
		float kante = reach * (0.26 + 0.16 * hash21(vec2(s + 5.0, seed)));
		loch = 1.0 - smoothstep(0.0, px, gerade - kante);
		milch = max(milch * step(kante, gerade), smoothstep(kante + 0.030, kante, gerade) * (0.45 + 0.5 * koernig));
	}
	return vec4(max(strahl, ring * 0.8) * mix(1.0, 0.4, clamp(r / reach, 0.0, 1.0)), milch, loch, (scherbe - 0.5) * nah);
}

void fragment() {
	vec4 pane = panes[clamp(v_pane, 0, 19)];
	float px = max(length(fwidth(UV)) * 0.7, 0.0004);
	float riss = 0.0;
	float milch = 0.0;
	float loch = 0.0;
	float ton = 0.0;
	for (int i = 0; i < hit_count; i++) {
		if (int(hits[i].w) != v_pane) {
			continue;
		}
		vec4 e = spruenge(UV - hits[i].xy, hits[i].z, float(i) * 17.3 + pane.z, fract(hits[i].w) > 0.25, pane.x > 1.5, px);
		riss = max(riss, e.x);
		milch = max(milch, e.y);
		loch = max(loch, e.z);
		ton += e.w;
	}
	if (pane.y < 0.5 && pane.x > 1.5) {
		loch = 1.0;                                    // Einscheibenglas fällt ganz heraus
	} else if (pane.x > 0.5 && pane.x < 1.5) {
		// Einscheibenglas gekrümelt: unregelmäßige Würfel, von weitem ein milchiger Schleier
		vec2 g = UV * 62.0;
		vec2 c = floor(g);
		float d1 = 9.0;
		float d2 = 9.0;
		float id = 0.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 o = c + vec2(float(x), float(y));
				vec2 f = o + 0.15 + 0.7 * vec2(hash21(o + pane.z), hash21(o.yx + 19.0 + pane.z)) - g;
				float d = dot(f, f);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					id = hash21(o + 5.0);
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
		float nahe = clamp(0.010 / px * 0.25, 0.0, 1.0);
		float rand = smoothstep(0.16, 0.03, sqrt(d2) - sqrt(d1));
		riss = max(riss, mix(0.42, rand * 0.75, nahe));
		milch = max(milch, 0.12 + 0.18 * vnoise(UV * 6.0 + pane.z));
		ton += (id - 0.5) * 0.7 * nahe;
	}
	// Glas wie die heile Scheibe, Scherben kippen leicht (heller, dunkler), Kanten milchig
	float weiss = clamp(max(riss * 0.85, milch), 0.0, 1.0);
	float film;
	float nass;
	float schleier;
	vec3 kipp;
	nasse_scheibe(v_local, normalize(v_normal), -VERTEX.z, v_schmutz, v_an, TIME, film, nass, schleier, kipp);
	ALBEDO = mix(mix(w_farbe * COLOR.rgb * (1.0 + clamp(ton, -0.6, 1.2)), MILCH, weiss), vec3(0.30, 0.28, 0.25), film);
	METALLIC = 0.2 * (1.0 - weiss);
	ROUGHNESS = clamp(mix(0.06 + 0.1 * abs(ton), 0.65, weiss) + film * 0.6 + schleier * 1.2, 0.0, 1.0);
	SPECULAR = mix(0.9, 0.6, weiss) * (1.0 - film);
	NORMAL = normalize(NORMAL + (vec3(hash11(ton * 91.0), hash11(ton * 57.0 + 3.0), 0.5) - 0.5) * 0.10 * min(abs(ton) * 3.0, 1.0) + (VIEW_MATRIX * MODEL_MATRIX * vec4(kipp, 0.0)).xyz);
	// Blut innen an der Scheibe: Spritzer mit Tropfen, die herunterlaufen
	float blut = 0.0;
	for (int i = 0; i < spat_count; i++) {
		if (int(spat[i].w) != v_pane) {
			continue;
		}
		vec2 q = UV - spat[i].xy;
		float r = spat[i].z;
		float ang = atan(q.y, q.x);
		float zack = r * (0.35 + 0.65 * pow(vnoise(vec2(ang * 3.2 + 9.0, float(i) * 7.0 + r * 31.0)), 1.6));
		blut = max(blut, smoothstep(zack, zack * 0.8, length(q)));
		vec2 g = q * 46.0;
		float tropfen = hash21(floor(g) + float(i) * 13.0);
		blut = max(blut, step(1.0 - 0.34 * (1.0 - length(q) / (r * 1.7)), tropfen) * smoothstep(0.42 * tropfen, 0.25 * tropfen, length(fract(g) - 0.5)) * step(length(q), r * 1.7));
		float bahn = floor(q.x * 38.0);
		float lauf = r * 1.7 * hash21(vec2(bahn, float(i) + 3.0));
		blut = max(blut, step(abs(q.x), r * 0.4) * step(0.62, hash21(vec2(bahn, float(i) + 40.0))) * step(-lauf, q.y) * step(q.y, 0.0) * smoothstep(0.30, 0.12, abs(fract(q.x * 38.0) - 0.5)));
	}
	float durch = (1.0 - v_blatt) * (1.0 - film) * see * (1.0 - smoothstep(15.0, 27.0, length(v_local - v_eye))) * (1.0 - weiss) * (0.35 + 0.65 * clamp(dot(NORMAL, VIEW), 0.0, 1.0));
	if (loch > 0.001 || durch > 0.01) {
		vec3 n;
		vec3 rd = normalize(v_local - v_eye);
		vec3 c = innen(v_local + rd * 0.01, rd, n);
		// durch heiles Glas: abgedunkelt und getönt, die Spiegelung bleibt
		ALBEDO = mix(ALBEDO, c * vec3(0.80, 0.88, 0.90) * (0.6 + 0.4 * abs(dot(n, rd))), durch);
		METALLIC *= 1.0 - durch;
		ALBEDO = mix(ALBEDO, c, loch);
		METALLIC *= 1.0 - loch;
		ROUGHNESS = mix(ROUGHNESS, 0.95, loch);
		SPECULAR *= 1.0 - loch * 0.8;
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz, loch));
	}
	ALBEDO += vec3(nass) * vec3(0.75, 0.82, 0.88) * (1.0 - loch);              // Tropfen liegen außen, vor den Leuten
	blut *= 1.0 - loch;
	ALBEDO = mix(ALBEDO, vec3(0.095, 0.003, 0.004), blut * 0.94);
	METALLIC *= 1.0 - blut;
}
