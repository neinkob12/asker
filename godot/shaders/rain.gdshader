// Regen als EIN festes Netz (Auftrag 56, Strang `tempo`): Jeder Strich ist ein Viereck, dessen Ecke der Vertex-Shader aus Zufallswert,
// Uhr und Kameraort ausrechnet. Kein Teilchensystem, nichts je Bild in GDScript, kein Sortieren, kein Schatten, keine Tiefe geschrieben.
// Die Tropfen fallen in der Welt (nicht mit der Kamera mit): Der Ort wird in einem Kasten um die Kamera umgeschlagen.
// VERTEX = Zufall (x, y, z) in 0..1, UV = Ecke (x: -1/1 quer, y: 0/1 längs), UV2 = (Tempo-Streuung, Reihenfolge für die Stärke).
shader_type spatial;
render_mode unshaded, world_vertex_coords, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, ambient_light_disabled;

uniform float amount : hint_range(0.0, 1.0) = 0.0;     // Anteil der Striche, die fallen
uniform vec2 slant = vec2(0.0);                        // Windneigung: Meter seitwärts je Meter Fall
uniform float area = 18.0;                             // Kantenlänge des Kastens (m)
uniform float height = 12.0;
uniform float below = 3.5;                             // so weit reicht er unter die Kamera
uniform float speed = 17.0;
uniform float drop_len = 0.6;
uniform float drop_width = 0.012;
uniform float opacity = 0.4;
uniform vec3 tint : source_color = vec3(0.78, 0.84, 0.95);
uniform float brightness = 1.0;                        // 1 Tag, nachts dunkler (die Laternen heben ihn dann an)
uniform vec4 lamps[6];                                 // nächste Laternen: Ort, w = Stärke (0 = keine)
uniform vec3 lamp_tint : source_color = vec3(1.0, 0.78, 0.5);
uniform float lamp_range = 8.0;

uniform vec4 room_a[3];                                // Läden im Haus: Mitte (xyz) und Drehung (Auftrag 62, Teil B)
uniform vec4 room_b[3];                                // halbe Breite, z hinten, z vorn (Hauswand), Höhe (0 = kein Raum)

varying flat vec4 v_col;

// Fällt der Tropfen in einem Laden? Dann ist da ein Dach.
bool im_raum(vec3 p) {
	for (int i = 0; i < 3; i++) {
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
		// zu viel für die jetzige Stärke: alle vier Ecken auf einem Punkt, die Karte verwirft das Viereck sofort (`POSITION` nur in
		// einem Zweig zu setzen geht nicht: Dann nimmt Godot es für alle, und es war gar kein Regen zu sehen)
		VERTEX = cam - vec3(0.0, 500.0, 0.0);
		v_col = vec4(0.0);
	} else {
		float fall = speed * (0.88 + 0.24 * UV2.x);
		float floor_y = cam.y - below;
		vec3 p;
		p.y = mod(r.y * height - TIME * fall - floor_y, height) + floor_y;
		p.xz = mod(r.xz * area - cam.xz, area) + cam.xz - 0.5 * area + slant * (cam.y - p.y);
		vec3 to = p - cam;
		float d = length(to);
		vec3 dir = normalize(vec3(slant.x, -1.0, slant.y));
		vec3 side = normalize(cross(dir, to / max(d, 0.001)) + vec3(1e-5, 0.0, 0.0));
		// Nie schmaler als ein Bildpunkt (sonst flimmert er); was dadurch zu breit wird, wird durchsichtiger
		float px = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		float w = max(drop_width, px);
		p += side * UV.x * w * 0.5 + dir * (UV.y - 0.5) * drop_len;
		// ganz nah (große Flächen im Bild) und am Rand des Kastens ausblenden
		float a = opacity * (drop_width / w) * smoothstep(0.7, 2.8, d) * (1.0 - smoothstep(area * 0.38, area * 0.5, length(to.xz)));
		float glow = 0.0;
		for (int i = 0; i < 6; i++) {
			float k = max(1.0 - distance(p, lamps[i].xyz) / lamp_range, 0.0);
			glow += lamps[i].w * k * k;
		}
		glow = min(glow, 1.4);
		v_col = vec4(tint * brightness + lamp_tint * glow, im_raum(p) ? 0.0 : min(a * (1.0 + glow * 0.8), 0.85));
		VERTEX = p;
	}
}

void fragment() {
	ALBEDO = v_col.rgb;
	ALPHA = v_col.a;
}
