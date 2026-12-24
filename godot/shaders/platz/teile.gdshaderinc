// Feine Autos in Fahrt (Auftrag 68, `scripts/platz/natur/auto_fein.gd`): welche Teile ein Netz zeigt und wie es verbeult ist.
// UV2.y × 32 = Nummer des Teils (1 bis 8 Türen und Klappen, 11 Räder, 12 Wischer). Gerechnet wird genau wie in `scripts/car_damage.gd` (`dent`,
// `_bent_core`, `_gaps`): Wer dort etwas ändert, zieht es hier nach (ansehen mit `tools/platz/film_fein.gd`).
instance uniform float teile : instance_index(3) = 0.0;       // 0 alles, > 0 ohne diese Teile (Summe aus 2^Nummer), < 0 nur dieses eine

const int BEULEN = 12;
uniform float kaputt = 0.0;
uniform int beulen = 0;
uniform vec4 beule_ort[BEULEN];          // Ort, Radius
uniform vec4 beule_weg[BEULEN];          // Richtung, Tiefe
uniform float beule_max = 0.3;
uniform vec4 knick = vec4(0.0);          // vorn, hinten, Seite der Stoßstange vorn und hinten
uniform vec4 knick_lage = vec4(0.0);     // Scharnier Haube (z), Heck (z), Höhe Haube, Heck
uniform vec4 wagen = vec4(1.0);          // Größe, Unterkante
uniform vec2 ohne_stange = vec2(0.0);
uniform vec3 schild_vorn = vec3(0.0, -9.0, 0.0);
uniform vec3 schild_hinten = vec3(0.0, -9.0, 0.0);

bool teil_weg(float nummer) {
	float k = floor(nummer * 32.0 + 0.5);
	if (teile == 0.0) {
		return false;
	}
	return teile < 0.0 ? k != -teile : mod(floor(teile / exp2(k)), 2.0) > 0.5;
}

vec3 beul_welle(vec3 v) {
	return vec3(
		sin(v.y * 19.0 + v.z * 13.0 + 1.7) * 0.6 + sin(v.z * 27.0 - v.y * 9.0) * 0.4,
		sin(v.z * 17.0 + v.x * 15.0 + 0.6) * 0.6 + sin(v.x * 25.0 + v.z * 8.0) * 0.4,
		sin(v.x * 18.0 - v.y * 14.0 + 2.9) * 0.6 + sin(v.y * 26.0 + v.x * 10.0) * 0.4);
}

vec3 klappe(vec3 p, float amount, float hinge, float dir, float y0) {
	float t = (p.z - hinge) * dir / max(wagen.z * 0.5 - hinge * dir, 0.2);
	if (t <= 0.0 || p.y <= y0) {
		return p;
	}
	t = min(t, 1.0);
	float up = smoothstep(y0, y0 + 0.16, p.y);
	float ridge = pow(max(sin(PI * pow(t, 0.85)), 0.0), 1.5);
	float across = 1.0 - smoothstep(0.26, 0.44, abs(p.x) / wagen.x);
	p.y += amount * 0.20 * ridge * across * up;
	p.z -= dir * amount * 0.07 * t * up;
	return p;
}

vec3 stange(vec3 p, float amount, float seite, float dir, float low) {
	float rand = wagen.z * 0.5 - 0.42 - p.z * dir;          // negativ = im letzten Stück
	if (rand >= 0.0 || p.y >= low) {
		return p;
	}
	float along = clamp(p.x * seite / (wagen.x * 0.4) * 0.5 + 0.5, 0.0, 1.0);
	float ends = clamp(-rand / 0.42, 0.0, 1.0) * (1.0 - smoothstep(low - 0.2, low, p.y));
	p.y -= 0.17 * amount * along * along * ends;
	p.x += 0.05 * amount * seite * ends;
	p.z += dir < 0.0 ? 0.06 * amount * along * ends : 0.0;
	return p;
}

vec3 verbeult_an(vec3 v) {
	vec3 p = v;
	for (int i = 0; i < beulen; i++) {
		float d = distance(p, beule_ort[i].xyz);
		if (d < beule_ort[i].w) {
			float f = 1.0 - d / beule_ort[i].w;
			f = f * f * (3.0 - 2.0 * f);
			vec3 h = beul_welle(v);
			vec3 o = p + beule_weg[i].xyz * beule_weg[i].w * f + vec3(h.x, h.y * 0.5, h.z) * beule_weg[i].w * 0.28 * f - v;
			float l = length(o);
			p = v + (l > beule_max ? o / l * beule_max : o);
		}
	}
	float low = wagen.w + wagen.y * 0.42;
	if (knick.x > 0.001) {
		p = stange(klappe(p, knick.x, knick_lage.x, -1.0, knick_lage.z), knick.x, knick.z, -1.0, low);
	}
	if (knick.y > 0.001) {
		p = stange(klappe(p, knick.y, knick_lage.y, 1.0, knick_lage.w), knick.y, knick.w, 1.0, low);
	}
	float tief = wagen.w + wagen.y * 0.4;
	if (p.y < tief && ohne_stange.x > 0.5) {
		p.z = max(p.z, -wagen.z * 0.5 + 0.34);
	}
	if (p.y < tief && ohne_stange.y > 0.5) {
		p.z = min(p.z, wagen.z * 0.5 - 0.34);
	}
	return p;
}

// Kennzeichen samt Halter bleiben eben: Sie folgen ihren beiden Enden und liegen vor dem Blech. Fehlt die Stoßstange, sind sie mit weg.
vec3 verbeult(vec3 v) {
	vec3 c = v.z < 0.0 ? schild_vorn : schild_hinten;
	vec3 a = abs(v - c);
	if (a.x > 0.29 || a.y > 0.085 || a.z > 0.05) {
		return verbeult_an(v);
	}
	float s = sign(c.z);
	if ((c.z < 0.0 ? ohne_stange.x : ohne_stange.y) > 0.5 && c.y < wagen.w + wagen.y * 0.4) {
		return c;
	}
	vec3 e = vec3(0.26, 0.0, 0.0);
	vec3 l = verbeult_an(c - e) - (c - e);
	vec3 r = verbeult_an(c + e) - (c + e);
	vec3 m = verbeult_an(c) - c;
	vec3 o = mix(l, r, clamp((v.x - c.x) / 0.52 + 0.5, 0.0, 1.0));
	o.z += max((m.z - 0.5 * (l.z + r.z)) * s, 0.0) * s + (dot(m, m) + dot(l, l) + dot(r, r) > 1e-6 ? 0.008 * s : 0.0);
	return v + o;
}
