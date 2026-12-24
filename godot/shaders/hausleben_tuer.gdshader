// Eine Haustür geht auf (Auftrag 69, docs/hausleben.md): Rechteck dicht vor der Nische der Wand. Der Sehstrahl trifft Laibung, Türblatt (dreht nach innen) oder
// den Hausflur mit Treppe; die Flurlampe geht mit der Tür an.
shader_type spatial;
render_mode cull_back, shadows_disabled;

#include "res://shaders/common.gdshaderinc"

instance uniform vec4 stand = vec4(0.0, 0.0, 1.0, 1.0);        // Winkel 0..1, Licht 0..1, halbe Breite, Höhe
instance uniform vec4 blatt : source_color = vec4(0.13, 0.08, 0.05, 1.0);
uniform float night : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_w;
varying vec2 p;
varying flat vec3 v_t;
varying flat vec3 v_n;

const float D = 0.30;

void vertex() {
	v_t = normalize(MODEL_MATRIX[0].xyz);
	v_n = normalize(MODEL_MATRIX[2].xyz);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	p = vec2(VERTEX.x * 2.0 * stand.z, VERTEX.y * stand.w);
}

void fragment() {
	if (stand.x < 0.004) {
		discard;
	}
	float hw = stand.z;
	float hoch = stand.w;
	float kampf = min(2.01, hoch - 0.35);
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_w);
	vec2 s = vec2(-dot(V, v_t), -V.y) / max(dot(V, v_n), 0.06);
	float tx = abs(s.x) > 1e-4 ? (sign(s.x) * hw - p.x) / s.x : 1e3;
	float ty = s.y < -1e-4 ? -p.y / s.y : 1e3;
	vec2 h = p + s * D;
	if (p.y > hoch || (min(tx, ty) > D && h.y > kampf)) {
		discard;                                              // Oberlicht und Bogen bleiben die der Wand
	}
	vec3 c = vec3(0.3);
	vec3 e = vec3(0.0);
	vec3 n = v_n;
	float rough = 0.7;
	float an = stand.y;
	vec3 warm = vec3(1.0, 0.80, 0.55);
	bool da = false;
	if (min(tx, ty) < D) {
		discard;                                              // Laibung und Stufe: von der Wand
	}
	float win = stand.x * 1.45;
	float cw = cos(win);
	float sw = sin(win);
	float nenner = s.x * sw + cw;                             // Bänder rechts
	float u = (hw - p.x - s.x * D) / nenner;
	float tiefe = D + sw * u;
	float y = p.y + s.y * tiefe;
	if (u > 0.0 && u < 2.0 * hw && y > 0.0 && y < kampf) {
		vec2 q = vec2(u / (2.0 * hw), y / kampf);
		float feld = rect(vec2(abs(q.x - 0.5), q.y), vec2(-0.1, 0.12), vec2(0.34, 0.42), vec2(0.004)) + rect(vec2(abs(q.x - 0.5), q.y), vec2(-0.1, 0.50), vec2(0.34, 0.92), vec2(0.004));
		c = blatt.rgb * mix(1.0, 0.78, feld);
		c = mix(c, vec3(0.45, 0.36, 0.2), rect(vec2(u, y), vec2(2.0 * hw - 0.12, 0.98), vec2(2.0 * hw - 0.06, 1.14), vec2(0.004)));
		n = normalize(v_n * cw - v_t * sw);
		rough = 0.45;
		e = c * warm * an * 0.12;
		da = true;
	}
	if (!da) {
		// Hausflur: 2,2 m breit, 5 m tief, halbhoch gefliest, hinten rechts die Treppe
		vec3 ro = vec3(h, 0.0);
		vec3 rd = vec3(s, 1.0);
		float b1 = (sign(rd.x) * 1.1 - ro.x) / (abs(rd.x) < 1e-3 ? 1e-3 : rd.x);
		float b2 = ((rd.y > 0.0 ? 2.9 : 0.0) - ro.y) / (abs(rd.y) < 1e-3 ? 1e-3 : rd.y);
		float b = min(min(abs(b1), abs(b2)), 5.0);
		vec3 q = ro + rd * b;
		float stufe = 0.0;
		for (int k = 0; k < 9; k++) {                         // Treppe: neun Stufen, von hinten nach vorn
			float zk = 2.2 + 0.28 * float(k);
			vec3 a = ro + rd * zk;
			if (zk < b && a.x > 0.0 && a.x < 1.1 && a.y > 0.18 * float(k) && a.y < 0.18 * float(k + 1)) {
				b = zk;
				q = a;
				stufe = 1.0;
				break;
			}
		}
		vec3 wand = mix(vec3(0.60, 0.56, 0.46), vec3(0.24, 0.34, 0.30), step(q.y, 1.25));
		wand = mix(wand, vec3(0.42, 0.36, 0.24), step(abs(q.y - 1.27), 0.03));
		c = wand;
		if (stufe > 0.5) {
			c = mix(vec3(0.34, 0.20, 0.11), vec3(0.50, 0.32, 0.18), step(0.80, fract(q.y / 0.18)));
		} else if (b == abs(b2)) {
			vec2 kachel = floor(q.xz / 0.2);
			c = rd.y > 0.0 ? vec3(0.62, 0.60, 0.56) : mix(vec3(0.44, 0.38, 0.30), vec3(0.16, 0.13, 0.12), mod(kachel.x + kachel.y, 2.0));
		} else if (b == 5.0) {
			c = mix(c, vec3(0.26, 0.16, 0.10), step(abs(q.x + 0.45), 0.42) * step(q.y, 2.0));
		}
		vec3 lampe = vec3(0.0, 2.75, 1.8);
		float nah = 1.0 / (0.6 + 0.35 * dot(q - lampe, q - lampe));
		e = warm * c * an * (0.10 + 0.95 * nah);
		c *= 0.16 * (1.0 - b / 6.5);
		rough = 0.9;
	}
	ALBEDO = c;
	EMISSION = e;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
