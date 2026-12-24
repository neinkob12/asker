// Aufschlag der Tropfen (Auftrag 68, scripts/platz/licht/spritzer.gd): je Instanz ein fester Fleck, an dem im Takt ein Tropfen zerspringt.
// INSTANCE_CUSTOM = (Zufall, Zufall, frei, 1 = hier regnet es).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float regen : hint_range(0.0, 1.0) = 0.0;
uniform float licht = 1.0;
uniform vec4 lampen[6];
uniform vec3 himmel : source_color = vec3(0.82, 0.88, 0.95);
uniform vec3 lamp_tint : source_color = vec3(1.0, 0.72, 0.42);

varying flat vec4 v_col;
varying flat float v_t;
varying flat float v_wurf;

float h1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void vertex() {
	float takt = 0.22 + 0.10 * INSTANCE_CUSTOM.x;
	float uhr = TIME / takt + INSTANCE_CUSTOM.y * 40.0;
	float wurf = floor(uhr) + INSTANCE_CUSTOM.x * 911.0;
	v_t = fract(uhr);
	v_wurf = wurf;
	float an = step(h1(wurf + 3.3), regen * 0.85) * INSTANCE_CUSTOM.w;
	vec3 mitte = MODEL_MATRIX[3].xyz + vec3(h1(wurf) - 0.5, 0.0, h1(wurf + 7.7) - 0.5) * 0.5;
	float d = distance(mitte, CAMERA_POSITION_WORLD);
	float gr = mix(0.035, 0.085, h1(wurf + 1.7) * h1(wurf + 5.1)) * an;
	vec3 q = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 p = mitte + q * VERTEX.x * gr + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.48) * gr * 0.8;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = p;
	float glanz = 0.0;
	for (int i = 0; i < 6; i++) {
		float k = max(1.0 - distance(mitte, lampen[i].xyz) / 8.0, 0.0);
		glanz += lampen[i].w * k;
	}
	v_col = vec4(himmel * licht * 1.1 + lamp_tint * glanz * 0.7, 1.0 - smoothstep(7.0, 11.0, d));
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);           // y: 0 am Boden, 1 oben
	float a = 0.0;
	// Ring am Boden, flach gesehen
	float r = length(vec2(p.x, (p.y - 0.06) * 5.0));
	a += (1.0 - smoothstep(0.0, 0.12, abs(r - v_t * 0.85))) * (1.0 - v_t) * 0.5;
	// Krone: ein paar Tröpfchen fliegen auf und fallen zurück
	for (int i = 0; i < 5; i++) {
		float z = h1(v_wurf + float(i) * 13.7);
		vec2 v = vec2((float(i) - 2.0) * 0.36 + (z - 0.5) * 0.3, 1.5 + z * 1.4);
		vec2 q = vec2(v.x * v_t, 0.05 + v.y * v_t - 2.6 * v_t * v_t);
		a += (1.0 - smoothstep(0.02, 0.075, distance(p, q))) * (1.0 - v_t * 0.6);
	}
	ALBEDO = v_col.rgb;
	ALPHA = clamp(a, 0.0, 1.0) * v_col.a * 0.55;
}
