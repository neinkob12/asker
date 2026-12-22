// Figuren: Farbe aus einer kleinen Palette je Person, Licht und Oberfläche je Farb-Platz (Auftrag 55, Strang figures).
// Die Vertexfarbe trägt den Farb-Platz (Rot, 0..255) und einen Schatten (Grün). UV und UV2 tragen den Ort in der Ruhelage
// (x, y, z in Metern, wandern nicht mit der Animation): daran hängen Gewebe, Falten, Schmutz und Wunden.
// Plätze (Reihenfolge wie PersonLook.SLOTS): 0 skin, 1 hair, 2 top, 3 top2, 4 bottom, 5 shoes, 6 sole, 7 eyewhite, 8 iris, 9 lip,
// 10 frame, 11 hat, 12 hat2, 13 brow, 14 stubble, 15 bottom2, 16 lens, 17 badge, 18 layer, 19 layer2, 20 acc, 21 acc2, 22 metal.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D pal : source_color, filter_nearest, repeat_disable;
uniform float lift = 0.0;            // nachts etwas aufhellen, damit Gesichter nicht absaufen
uniform float wet = 0.0;             // 0 trocken .. 1 nass (Stoff dunkler und glänzender)
uniform float wrinkle = 0.3;         // Alter der Haut: 0 glatt .. 1 faltig
uniform float grime = 0.0;           // Schmutz an Knien, Ellbogen, Saum und Schuhen
uniform float smooth_amount = 1.0;   // 0 = ganz flach schattiert (Stil), 1 = weich nach Platz
// Wunden (gehört Strang gore): je Eintrag xyz = Ort in der Ruhelage des Modells, w = Radius in Metern (0 = aus)
uniform vec4 wounds[8];
uniform vec4 wound_color : source_color = vec4(0.30, 0.02, 0.03, 1.0);
uniform float wound_amount = 1.0;
// Je Figur: Blick der Augen (in der Ebene des Kopfes, -1..1), Lidschlag (0 offen .. 1 zu), Achsen des Kopfes
instance uniform vec2 gaze = vec2(0.0);
instance uniform float blink = 0.0;
instance uniform vec3 head_r = vec3(1.0, 0.0, 0.0);
instance uniform vec3 head_u = vec3(0.0, 1.0, 0.0);

varying float slot_f;
varying float shade_f;
varying vec3 rest;
varying float face_y;
varying vec2 eye_uv;                // örtliche Koordinate auf Augapfel und Iris (0..1), aus Blau und Alpha der Eckpunktfarbe

const float KNEE_Y = 0.53;
const float ELBOW_X = 0.466;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	slot_f = COLOR.r * 255.0;
	shade_f = COLOR.g;
	rest = vec3(UV, UV2.x);
	face_y = 1.575 + (rest.y - 1.575) / 0.865;      // Höhe im Gesicht im alten, größeren Kopfmaß (HEAD_SCALE in build_people.py)
	eye_uv = vec2(COLOR.b, COLOR.a);
	if (int(slot_f + 0.5) == 8) {
		// Die Iris folgt dem Blick: ein Stück in der Ebene des Kopfes verschieben
		VERTEX += (head_r * gaze.x + head_u * gaze.y) * 0.0052;
	}
}

void fragment() {
	int s = int(slot_f + 0.5);
	vec3 c = texelFetch(pal, ivec2(s, 0), 0).rgb;
	vec3 skin_c = texelFetch(pal, ivec2(0, 0), 0).rgb;
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	bool is_skin = s == 0 || s == 9 || s == 14;
	bool is_hair = s == 1 || s == 13;
	bool is_eye = s == 7 || s == 8;
	bool is_cloth = s == 2 || s == 3 || s == 4 || s == 15 || s == 18 || s == 19 || s == 20 || s == 21 || s == 11 || s == 12;
	float soft = is_skin ? 0.9 : (is_eye || s == 16 ? 1.0 : (is_hair ? 0.7 : (is_cloth ? 0.68 : (s == 5 || s == 6 ? 0.85 : 0.5))));
	NORMAL = normalize(mix(flat_n, normalize(NORMAL), soft * smooth_amount));
	float rough = 0.86;
	float spec = 0.18;
	float metallic = 0.0;
	vec3 back = vec3(0.0);
	float rim = 0.0;
	float aa_w = clamp(1.0 - fwidth(rest.x + rest.y) * 700.0, 0.0, 1.0);

	if (is_skin) {
		rough = 0.64;
		spec = 0.32;
		rim = 0.5;
		back = vec3(0.10, 0.035, 0.02);
		// Poren und leichte Hautunruhe
		float n = vnoise(rest * 260.0) * 0.5 + vnoise(rest * 90.0) * 0.5;
		c *= 1.0 - 0.07 * (n - 0.5);
		// Gesicht: Falten (Stirn, Augenwinkel, Mundfalten) wachsen mit dem Alter
		bool head = face_y > 1.58 && rest.z > 0.02;
		if (head && s == 0) {
			float fore = smoothstep(0.0, 1.0, sin(face_y * 230.0 + vnoise(rest * 60.0) * 2.5)) * smoothstep(1.80, 1.84, face_y) * (1.0 - smoothstep(1.90, 1.93, face_y));
			float crow = smoothstep(0.75, 1.0, sin((rest.x - sign(rest.x) * 0.058) * 300.0 + face_y * 160.0)) * (1.0 - smoothstep(0.0, 0.03, abs(abs(rest.x) - 0.062))) * step(1.70, face_y) * step(face_y, 1.79);
			float mouth = smoothstep(0.7, 1.0, sin((abs(rest.x) - 0.035 + (1.70 - face_y) * 0.25) * 340.0)) * smoothstep(0.0, 0.03, abs(face_y - 1.665)) * step(abs(rest.x), 0.07) * step(1.60, face_y) * step(face_y, 1.69);
			float lines = clamp(fore * 0.7 + crow + mouth * 0.8, 0.0, 1.0) * aa_w;
			c *= 1.0 - 0.22 * wrinkle * lines;
			// Altersflecken und ein Hauch Rot auf Wangen und Nase
			c = mix(c, c * vec3(1.06, 0.93, 0.9), 0.5 * smoothstep(0.55, 0.8, vnoise(rest * 55.0)) * wrinkle);
			c = mix(c, c * vec3(1.05, 0.92, 0.9), 0.25 * smoothstep(0.5, 0.0, abs(face_y - 1.66)) * smoothstep(0.03, 0.07, abs(rest.x)));
		}
		if (s == 9) {
			rough = 0.42;
			spec = 0.55;
			// Lippen als weiche Linse mit dunkler Mundlinie (örtliche Koordinate wie bei den Augen)
			vec2 ql = (eye_uv - 0.5) * 2.0;
			float lens = 1.0 - pow(abs(ql.x), 1.7);
			if (abs(ql.y) > lens * (ql.y > 0.0 ? 0.85 : 1.0)) {
				discard;
			}
			c = mix(c, c * 0.5, smoothstep(0.30, 0.0, abs(ql.y - 0.06)));
		}
	} else if (is_hair) {
		rough = 0.52;
		spec = 0.4;
		rim = 0.35;
		float strands = 0.5 + 0.5 * sin(rest.y * 520.0 + rest.x * 340.0 + vnoise(rest * 70.0) * 4.0);
		c *= 0.9 + 0.2 * strands * aa_w + 0.1 * (1.0 - aa_w);
	} else if (is_eye) {
		rough = s == 8 ? 0.12 : 0.22;
		spec = 0.9;
		// Lidschlag: Augen schließen sich zur Haut
		c = mix(c, skin_c * 0.93, clamp(blink * 1.4, 0.0, 1.0));
		vec2 q = (eye_uv - 0.5) * 2.0;
		if (s == 8) {
			// Iris rund, Pupille in der Mitte, ein Lichtpunkt
			float rr = length(q);
			if (rr > 1.0) {
				discard;
			}
			c *= mix(0.18, 1.0, smoothstep(0.30, 0.46, rr));
			c = mix(c, vec3(1.0), 0.85 * smoothstep(0.30, 0.14, length(q - vec2(0.38, 0.42))));
			c *= mix(1.0, 0.7, smoothstep(0.75, 1.0, rr));
		} else {
			// Augapfel als Mandel: oben flacher, unten runder; am Oberlid ein Schatten
			float e = length(vec2(q.x, q.y * (q.y > 0.0 ? 1.25 : 1.05)));
			if (e > 1.0) {
				discard;
			}
			c = mix(c, skin_c * 0.7, 0.5 * smoothstep(0.35, 0.95, q.y));
			c *= mix(1.0, 0.82, smoothstep(0.6, 1.0, abs(q.x)));
		}
	} else if (s == 16) {
		rough = 0.06;
		spec = 1.0;
		c *= 0.8;
	} else if (s == 22) {
		rough = 0.3;
		metallic = 0.85;
		spec = 0.7;
	} else if (is_cloth) {
		rough = 0.88;
		spec = 0.14;
		rim = 0.12;
		// Webstruktur: feines Gitter, aus der Ferne verschwindend
		float weave = sin(rest.x * 1050.0) * sin(rest.y * 1050.0 + rest.z * 140.0) * 0.5 + 0.5;
		float fibre = vnoise(rest * 380.0);
		c *= 1.0 - 0.10 * aa_w * (weave * 0.6 + fibre * 0.4 - 0.5);
		// Falten: lange, weiche Streifen
		c *= 1.0 - 0.07 * (vnoise(vec3(rest.x * 18.0, rest.y * 55.0, rest.z * 18.0)) - 0.5);
	} else if (s == 5 || s == 6) {
		rough = s == 6 ? 0.9 : 0.55;
		spec = 0.3;
	}

	// Schmutz: Knie, Ellbogen, Saum der Hose, Schuhe
	if (grime > 0.01 && (is_cloth || s == 5 || s == 6)) {
		float knee = smoothstep(0.11, 0.0, abs(rest.y - KNEE_Y));
		float elbow = smoothstep(0.09, 0.0, abs(abs(rest.x) - ELBOW_X)) * step(1.30, rest.y);
		float hem = smoothstep(0.30, 0.04, rest.y);
		float gn = vnoise(rest * 85.0);
		float amt = clamp((knee * 0.7 + elbow * 0.6 + hem * 0.8) * (0.3 + gn) * grime * 1.2, 0.0, 0.42);
		c = mix(c, c * vec3(0.55, 0.48, 0.40) + vec3(0.03, 0.02, 0.01), amt);
		rough = mix(rough, 0.95, amt);
	}
	// Nässe: Stoff dunkler, alles glänzt
	if (wet > 0.01) {
		c *= 1.0 - 0.28 * wet * (is_skin ? 0.3 : 1.0);
		rough = mix(rough, is_skin ? 0.42 : 0.38, wet);
		spec = mix(spec, 0.6, wet);
	}
	// Wunden (Strang gore)
	for (int i = 0; i < 8; i++) {
		float r = wounds[i].w;
		if (r > 0.0) {
			float m = smoothstep(r, r * 0.5, distance(rest, wounds[i].xyz)) * wound_amount;
			c = mix(c, wound_color.rgb, m * 0.92);
			rough = mix(rough, 0.2, m);
			spec = mix(spec, 0.8, m);
		}
	}
	ALBEDO = c * shade_f;
	EMISSION = c * shade_f * lift;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metallic;
	RIM = rim * 0.4;
	RIM_TINT = 0.5;
	BACKLIGHT = back;
}
