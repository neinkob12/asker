// Feiner Regen des Vorzeige-Platzes (Auftrag 68): dasselbe Netz und dieselben Werte wie `rain.gdshader` (scripts/life/ambient/rain_fx.gd),
// aber Tropfen statt Striche: kurz (Belichtung rund 1/80 s), weich an den Rändern, so hell wie das Licht dahinter. Am Tag sieht man sie
// fast nur vor Dunklem, nachts leuchten sie um Lampen und Scheinwerfer auf (Streulicht nach vorn).
shader_type spatial;
render_mode unshaded, world_vertex_coords, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, ambient_light_disabled;

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 slant = vec2(0.0);
uniform float area = 24.0;
uniform float height = 12.0;
uniform float below = 3.5;
uniform vec4 lamps[6];
uniform vec3 lamp_tint : source_color = vec3(1.0, 0.72, 0.42);
uniform float lamp_range = 7.5;
uniform vec4 room_a[6];
uniform vec4 room_b[6];
uniform float licht = 1.0;                             // Helligkeit des Himmels (scripts/platz/licht.gd)
uniform vec3 himmel : source_color = vec3(0.82, 0.88, 0.95);
uniform float deckung = 0.30;

varying flat vec4 v_col;

bool im_raum(vec3 p) {
	for (int i = 0; i < 6; i++) {
		vec3 q = p - room_a[i].xyz;
		float cs = cos(room_a[i].w);
		float sn = sin(room_a[i].w);
		float x = cs * q.x - sn * q.z;
		float z = sn * q.x + cs * q.z;
		if (abs(x) < room_b[i].x && z > room_b[i].y && z < room_b[i].z && q.y < room_b[i].w + 0.4) {
			return true;
		}
	}
	return false;
}

void vertex() {
	vec3 r = VERTEX;
	vec3 cam = CAMERA_POSITION_WORLD;
	if (UV2.y >= amount) {
		VERTEX = cam - vec3(0.0, 500.0, 0.0);
		v_col = vec4(0.0);
	} else {
		float gross = UV2.x * UV2.x;                       // viele kleine, wenige große Tropfen
		float tempo = mix(5.5, 9.5, gross);
		// Tropfen in drei Kästen um den Kopf: nah viele feine, weiter weg nur noch die großen als Schleier
		float weite = mix(8.0, area, fract(UV2.x * 7.31));
		float boden = cam.y - below;
		vec3 p;
		p.y = mod(r.y * height - TIME * tempo - boden, height) + boden;
		p.xz = mod(r.xz * weite - cam.xz, weite) + cam.xz - 0.5 * weite + slant * (cam.y - p.y) * (1.5 - 0.5 * gross);
		vec3 to = p - cam;
		float d = length(to);
		vec3 dir = normalize(vec3(slant.x * 1.8, -1.0, slant.y * 1.8));
		vec3 side = normalize(cross(dir, to / max(d, 0.001)) + vec3(1e-5, 0.0, 0.0));
		float breit = mix(0.0022, 0.0042, gross);
		float lang = tempo * 0.0125 * mix(0.8, 1.3, fract(UV2.x * 3.7));
		float px = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		float w = max(breit * 2.2, px * 1.5);              // 2,2: Der weiche Rand liegt außen
		p += side * UV.x * w * 0.5 + dir * (UV.y - 0.5) * lang;
		float a = deckung * min(breit * 2.2 / w * 1.6, 1.0) * smoothstep(0.8, 3.2, d) * (1.0 - smoothstep(weite * 0.36, weite * 0.5, length(to.xz)));
		vec3 blick = to / max(d, 0.001);
		float glanz = 0.0;
		for (int i = 0; i < 6; i++) {
			vec3 l = lamps[i].xyz - p;
			float ld = length(l);
			float k = max(1.0 - ld / lamp_range, 0.0);
			float vorn = max(dot(blick, l / max(ld, 0.05)), 0.0);
			glanz += lamps[i].w * k * k * (0.25 + 2.2 * vorn * vorn * vorn * vorn);
		}
		v_col = vec4(himmel * licht * 1.25 + lamp_tint * glanz * 1.2, im_raum(p) ? 0.0 : min(a * (1.0 + glanz * 0.8), 0.8));
		VERTEX = p;
	}
}

void fragment() {
	float quer = 1.0 - abs(UV.x);                          // UV.x läuft von -1 bis 1
	float laengs = smoothstep(0.0, 0.25, UV.y) * (1.0 - smoothstep(0.7, 1.0, UV.y));
	ALBEDO = v_col.rgb;
	ALPHA = v_col.a * smoothstep(0.0, 0.8, quer) * laengs;
}
