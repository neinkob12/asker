// Innenraum heiler Autos am Vorzeige-Platz: ein Strahl gegen Sitze, Lehnen, Kopfstützen, Armaturenbrett, Lenkrad, Konsole, Türen und Himmel.
// Die Maße setzt `AutoLook` je Modell aus den Scheiben (`CarGlass.layout_of`); ohne sie bleibt das alte Glas.
uniform float cab_da = 0.0;
uniform vec3 cab_min = vec3(-0.75, 0.35, -1.0);
uniform vec3 cab_max = vec3(0.75, 1.4, 1.6);
uniform float belt = 0.95;
uniform float bench = 1.0;
uniform vec3 seat = vec3(0.32, 1.2, 0.1);
uniform vec2 rear = vec2(1.2, 1.1);

// Kasten mit runden Kanten als dicke Kapsel-Platte wäre teuer; ein Kasten mit weich gedrehter Normale genügt hinter getöntem Glas
void innen_kasten(vec3 ro, vec3 rd, vec3 mitte, vec3 halb, float neigung, vec3 farbe, inout float best, inout vec3 n, inout vec3 c) {
	float cs = cos(neigung);
	float sn = sin(neigung);
	vec3 o = ro - mitte;
	o.yz = vec2(cs * o.y - sn * o.z, sn * o.y + cs * o.z);
	vec3 d = rd;
	d.yz = vec2(cs * d.y - sn * d.z, sn * d.y + cs * d.z);
	vec3 inv = 1.0 / d;
	vec3 t0 = (-halb - o) * inv;
	vec3 t1 = (halb - o) * inv;
	vec3 lo = min(t0, t1);
	vec3 hi = max(t0, t1);
	float tn = max(lo.x, max(lo.y, lo.z));
	float tf = min(hi.x, min(hi.y, hi.z));
	if (tn < tf && tn > 0.0 && tn < best) {
		vec3 q = (o + d * tn) / halb;
		vec3 e = pow(abs(q), vec3(6.0)) * sign(q);                         // Kanten rund
		vec3 m = normalize(e + 1e-4);
		m.yz = vec2(cs * m.y + sn * m.z, -sn * m.y + cs * m.z);
		best = tn;
		n = m;
		vec2 naht = abs(q.xy);
		float saum = smoothstep(0.03, 0.0, abs(naht.x - 0.62)) * step(abs(q.z), 1.01);
		c = farbe * (1.0 - 0.45 * saum);
	}
}

// Farbe dessen, was man sieht, schon mit Licht: 1 = so hell wie eine weiße Fläche draußen im Schatten
vec3 platz_innen(vec3 ro, vec3 rd, float wer, float px) {
	rd += vec3(1e-5);
	vec3 inv = 1.0 / rd;
	vec3 ende = max((cab_min - ro) * inv, (cab_max - ro) * inv);
	float t = max(min(ende.x, min(ende.y, ende.z)), 0.02);
	vec3 n = -sign(rd) * step(ende, vec3(t + 1e-5));
	n = dot(n, n) < 0.5 ? vec3(0.0, 1.0, 0.0) : normalize(n);
	vec3 p = ro + rd * t;
	bool hellgrau = wer > 0.72;
	vec3 stoff = wer < 0.45 ? vec3(0.050, 0.051, 0.055) : (hellgrau ? vec3(0.30, 0.275, 0.24) : vec3(0.13, 0.128, 0.13));
	vec3 dunkel = vec3(0.034, 0.035, 0.038);
	vec3 c = vec3(0.05);
	float licht = -1.0;
	if (n.y < -0.5) {
		c = vec3(0.42, 0.41, 0.385);                                      // Dachhimmel
	} else if (n.y > 0.5) {
		c = vec3(0.018);
	} else {
		// Tür- und Heckverkleidung, darüber die Fenster gegenüber: dort sieht man hinaus auf die Straße
		float fenster = smoothstep(belt + 0.02 - px, belt + 0.02 + px, p.y) * (1.0 - smoothstep(cab_max.y - 0.075 - px, cab_max.y - 0.075 + px, p.y));
		if (abs(n.x) > 0.5) {
			float s1 = smoothstep(0.045 + px, 0.045, abs(p.z - (seat.z + 0.24)));                 // B- und C-Säule
			float s2 = smoothstep(0.06 + px, 0.06, abs(p.z - (rear.y + 0.30)));
			fenster *= 1.0 - max(s1, s2);
			fenster *= smoothstep(cab_min.z + 0.10, cab_min.z + 0.10 + (p.y - belt) * 1.2 + 0.02, p.z);
		}
		c = mix(p.y > belt - 0.10 ? dunkel : mix(dunkel, stoff, 0.55), vec3(0.0), fenster);
		if (fenster > 0.5) {
			vec3 draussen = strasse_gerechnet(normalize(rd), 0.2);
			licht = 1.0;
			c = draussen * 0.55 / max(dot(probe_horizont, vec3(0.3, 0.5, 0.2)), 0.02);
		}
	}
	float w = cab_max.x;
	float z0 = cab_min.z;
	float boden = cab_min.y;
	float best = t;
	vec3 alt_c = c;
	// Armaturenbrett mit Hutze und Bildschirm, Konsole
	innen_kasten(ro, rd, vec3(0.0, belt - 0.21, z0 + 0.34), vec3(w, 0.15, 0.30), -0.06, dunkel, best, n, c);
	innen_kasten(ro, rd, vec3(-seat.x, belt - 0.045, z0 + 0.58), vec3(0.17, 0.045, 0.09), -0.2, dunkel * 0.8, best, n, c);
	innen_kasten(ro, rd, vec3(0.02, belt - 0.02, z0 + 0.62), vec3(0.125, 0.065, 0.008), 0.18, vec3(0.012, 0.014, 0.018), best, n, c);
	innen_kasten(ro, rd, vec3(0.0, belt - 0.46, z0 + 1.05), vec3(0.11, 0.10, 0.55), 0.0, dunkel, best, n, c);
	// Vordersitze: Sitzfläche, Lehne leicht nach hinten, Kopfstütze
	for (int i = 0; i < 2; i++) {
		float x = i == 0 ? -seat.x : seat.x;
		float h = 0.30 * w;
		innen_kasten(ro, rd, vec3(x, seat.y - 0.78, seat.z - 0.06), vec3(h, 0.085, 0.27), 0.12, stoff, best, n, c);
		innen_kasten(ro, rd, vec3(x, seat.y - 0.42, seat.z + 0.24), vec3(h * 0.98, 0.33, 0.062), -0.26, stoff, best, n, c);
		innen_kasten(ro, rd, vec3(x, seat.y - 0.005, seat.z + 0.325), vec3(0.125, 0.088, 0.045), -0.16, stoff, best, n, c);
	}
	if (bench > 0.5) {
		innen_kasten(ro, rd, vec3(0.0, rear.x - 0.74, rear.y - 0.05), vec3(w * 0.96, 0.085, 0.28), 0.10, stoff, best, n, c);
		innen_kasten(ro, rd, vec3(0.0, rear.x - 0.37, rear.y + 0.26), vec3(w * 0.96, 0.31, 0.065), -0.28, stoff, best, n, c);
		for (int i = -1; i < 2; i += 2) {
			innen_kasten(ro, rd, vec3(float(i) * seat.x * 1.05, rear.x - 0.02, rear.y + 0.345), vec3(0.12, 0.062, 0.04), -0.12, stoff, best, n, c);
		}
	}
	innen_kasten(ro, rd, vec3(0.0, cab_max.y - 0.10, z0 + 0.62), vec3(0.115, 0.032, 0.012), 0.12, vec3(0.02), best, n, c);       // Innenspiegel
	// Lenkrad: Ring in einer schrägen Ebene vor dem Fahrer (links)
	vec3 rc = vec3(-seat.x, belt - 0.07, z0 + 0.80);
	vec3 rn = normalize(vec3(0.0, 0.42, 1.0));
	float tr = dot(rc - ro, rn) / dot(rd, rn);
	if (tr > 0.0 && tr < best) {
		vec3 q = ro + rd * tr - rc;
		float r = length(q);
		if (abs(r - 0.18) < 0.013 || r < 0.052 || (r < 0.17 && abs(q.y) < 0.016) || (r < 0.17 && q.y < 0.0 && abs(q.x) < 0.018)) {
			best = tr;
			c = vec3(0.028);
			n = normalize(rn * -sign(dot(rd, rn)) + q * (r - 0.18) * 30.0);
			licht = -1.0;
		}
	}
	if (best < t) {
		licht = -1.0;
	}
	if (licht > 0.0) {
		return c;
	}
	// Licht: kommt durch die Scheiben, also von oben an der Fensterlinie; nach unten wird es dunkel
	vec3 at = ro + rd * best;
	float hoehe = smoothstep(boden, belt + 0.18, at.y);
	float vorn = 1.0 - smoothstep(z0, z0 + 1.6, at.z);
	float l = mix(0.05, 0.62, hoehe * hoehe) * (0.55 + 0.45 * n.y) + 0.16 * hoehe * abs(n.x) + 0.30 * vorn * max(n.y, 0.0) * hoehe;
	return c * l * 1.55;
}
