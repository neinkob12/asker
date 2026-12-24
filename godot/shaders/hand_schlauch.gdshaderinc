// Schlauch entlang des Arms (Auftrag 67, `HandSleeve`): legt das Netz an `orte`/`drehungen` und rechnet Falten. Für Ärmel und nackten Oberarm.
uniform float lift = 0.05;
uniform float fade_near = 0.0;
uniform float fade_far = 0.0;
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}


uniform vec3 orte[24];
uniform vec4 drehungen[24];
uniform float beugung = 0.0;
uniform float seite = 1.0;
uniform float falten = 1.0;
uniform float ellbogen = 0.27;
uniform float anfang = 0.04;
uniform vec4 stoff : source_color = vec4(0.3, 0.35, 0.2, 1.0);
uniform vec4 bund : source_color = vec4(0.4, 0.45, 0.3, 1.0);
varying float tief;
varying float am_bund;

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 a = i.xy + i.z * vec2(37.0, 17.0);
	vec2 b = a + vec2(37.0, 17.0);
	float u = mix(mix(hash(a), hash(a + vec2(1.0, 0.0)), f.x), mix(hash(a + vec2(0.0, 1.0)), hash(a + vec2(1.0, 1.0)), f.x), f.y);
	float v = mix(mix(hash(b), hash(b + vec2(1.0, 0.0)), f.x), mix(hash(b + vec2(0.0, 1.0)), hash(b + vec2(1.0, 1.0)), f.x), f.y);
	return mix(u, v, f.z);
}

// Wulst: rund oben, schmal im Tal
float ridge(float n) {
	float r = 1.0 - abs(n * 2.0 - 1.0);
	return r * r * (3.0 - 2.0 * r);
}

// Höhe des Stoffs (m) an der Stelle `a` um den Arm (Armbeuge bei +y) und `s` am Arm
float fold(vec2 a, float s) {
	float wo = seite * 7.0;
	float d = s - ellbogen;
	// große, schräge Züge: laufen um den Arm herum und verdrehen sich mit ihm
	float w = s * 9.0;
	vec2 t = vec2(a.x * cos(w) - a.y * sin(w), a.x * sin(w) + a.y * cos(w));
	float lang = ridge(noise3(vec3(t * 1.05 + wo, s * 17.0 + a.x * 0.8)));
	// vor dem Bündchen staut sich der Stoff
	float c = s - anfang - 0.035;
	float stau = exp(-max(c, 0.0) * max(c, 0.0) / 0.0022) * smoothstep(-0.004, 0.012, c);
	float quer = ridge(noise3(vec3(a * 0.75 + wo + 3.0, s * 46.0 + a.y * 1.3)));
	// Armbeuge: tiefe Falten, strahlenförmig von innen; außen spannt der Stoff
	float innen = smoothstep(-0.55, 0.85, a.y);
	float knick = exp(-d * d / 0.0042);
	float beuge = ridge(noise3(vec3(a.x * 1.1 + wo, a.y * 0.4, d * 34.0 * (1.35 - 0.6 * a.y) + a.x * 0.7)));
	float h = (lang - 0.45) * mix(0.0046, 0.0058, smoothstep(0.02, 0.2, d)) * smoothstep(0.0, 0.03, c) * (1.0 - 0.7 * knick * (1.0 - innen));
	h += (quer - 0.4) * 0.0058 * stau;
	h += (beuge - 0.5) * knick * innen * mix(0.002, 0.012, beugung);
	h += knick * (1.0 - innen) * 0.003 * beugung;
	return h;
}

vec3 turn(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

void vertex() {
	float r = VERTEX.x;
	int k = clamp(int(floor(VERTEX.z)), 0, 22);
	float u = VERTEX.z - float(k);
	vec4 q = normalize(mix(drehungen[k], drehungen[k + 1], u));
	vec3 p = mix(orte[k], orte[k + 1], u);
	float s = UV2.x;
	float frei = (1.0 - UV2.y) * falten;
	const float SCHRITT = 0.0025;
	float h = fold(UV, s) * frei;
	vec2 quer = vec2(-UV.y, UV.x);
	float ha = fold(normalize(UV + quer * 0.05), s) * frei;
	float hs = fold(UV, s + SCHRITT) * frei;
	// in der engen Armbeuge weicht der Stoff nach innen aus, statt sich zu durchdringen
	float eng = exp(-(s - ellbogen) * (s - ellbogen) / 0.002) * max(UV.y, 0.0) * beugung;
	float rr = r * (1.0 - 0.30 * eng) + h;
	vec3 lokal = vec3(UV * vec2(1.0, 0.93) * rr, 0.0);
	vec3 n = normalize(vec3(UV - quer * (ha - h) / (0.05 * r), -(hs - h) / SCHRITT));
	VERTEX = p + turn(q, lokal);
	NORMAL = turn(q, n);
	tief = clamp(0.5 + h / 0.007, 0.0, 1.0) - 0.4 * eng;
	am_bund = smoothstep(0.012, 0.0, abs(s - anfang - 0.036)) * frei;
}

