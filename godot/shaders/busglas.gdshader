// Kaputte Scheibe des Linienbusses (Auftrag 67, `bus_glass.gd`): durchsichtig, dahinter steht der echte Innenraum.
//   UV  = Ort auf der Scheibe in Metern, UV2.x = Nummer der Scheibe
//   hits[i]  = Ort (xy, m), Reichweite der Risse (z, m), Scheibe (w, +0,5 = Einschuss)
//   panes[k] = x: 0 heil/gerissen, 1 krümelig, 2 heraus, y: 1 = Verbundglas (Frontscheibe), z: Würfelzahl
shader_type spatial;
render_mode cull_back;

#include "common.gdshaderinc"

uniform vec4 hits[16];
uniform int hit_count = 0;
uniform vec4 panes[20];

varying flat int v_pane;

void vertex() {
	v_pane = int(UV2.x + 0.5);
}

// Stern um einen Treffer: x = Riss, y = milchig, z = Loch
vec3 stern(vec2 p, float reach, float seed, bool schuss, bool offen, float px) {
	float r = length(p);
	if (r > reach * 1.3) {
		return vec3(0.0);
	}
	float n = schuss ? 13.0 : 19.0;
	float ang = (atan(p.y, p.x) / TAU + 0.5) * n;
	float i = floor(ang);
	float mitte = i + 0.5 + (hash21(vec2(i, seed)) - 0.5) * 0.5 + (vnoise(vec2(r * 11.0, i * 7.0 + seed)) - 0.5) * 0.4;
	float lang = reach * (0.35 + 0.9 * hash21(vec2(i + 31.0, seed)));
	float w = mix(0.0024, 0.0010, clamp(r / reach, 0.0, 1.0));
	float strahl = smoothstep(w + px, w, abs(ang - mitte) * r * TAU / n) * smoothstep(lang, lang * 0.8, r) * clamp(w * 2.4 / px, 0.12, 1.0);
	float q = log(max(r, 0.002) / 0.016) / log(1.55);
	float k = floor(q);
	float h = hash21(vec2(k + 3.0, i + seed));
	float ring = q < 0.0 ? 0.0 : smoothstep(w + px, w, abs(q - k - 0.3 - 0.4 * h) * r * log(1.55)) * step(h, 0.9 - 0.75 * r / reach) * clamp(w * 2.4 / px, 0.12, 1.0);
	float grob = vnoise(p * 160.0 + seed);
	float milch = smoothstep(schuss ? 0.035 : 0.06, 0.012, r * (0.7 + 0.6 * grob));
	float loch = schuss ? 1.0 - smoothstep(0.0, px, r - 0.011 - 0.004 * grob) : 0.0;
	if (offen && !schuss) {
		loch = 1.0 - smoothstep(0.0, px, r - reach * (0.30 + 0.14 * hash21(vec2(i + 5.0, seed))));
	}
	return vec3(max(strahl, ring * 0.8), milch, loch);
}

void fragment() {
	vec4 pane = panes[clamp(v_pane, 0, 19)];
	float px = max(length(fwidth(UV)) * 0.7, 0.0004);
	float riss = 0.0;
	float milch = 0.0;
	float loch = 0.0;
	for (int i = 0; i < hit_count; i++) {
		if (int(hits[i].w) != v_pane) {
			continue;
		}
		vec3 e = stern(UV - hits[i].xy, hits[i].z, float(i) * 17.3 + pane.z, fract(hits[i].w) > 0.25, pane.x > 1.5, px);
		riss = max(riss, e.x);
		milch = max(milch, e.y);
		loch = max(loch, e.z);
	}
	if (pane.y < 0.5 && pane.x > 1.5) {
		loch = 1.0;                                    // Einscheibenglas fällt ganz heraus
	} else if (pane.x > 0.5 && pane.x < 1.5) {
		vec2 g = UV * 62.0;                            // gekrümelt: feine Würfel, von weitem ein Schleier
		vec2 c = floor(g);
		vec2 f = abs(fract(g + 0.35 * vec2(vnoise(g * 0.7), vnoise(g.yx * 0.7 + 9.0))) - 0.5);
		float nahe = clamp(0.0025 / px, 0.0, 1.0);
		riss = max(riss, mix(0.32, smoothstep(0.40, 0.49, max(f.x, f.y)) * 0.8, nahe));
		milch = max(milch, 0.20 + 0.16 * vnoise(UV * 6.0 + pane.z) + 0.10 * (hash21(c) - 0.5) * nahe);
	}
	if (loch > 0.98) {
		discard;
	}
	float weiss = clamp(max(riss * 0.85, milch), 0.0, 1.0);
	ALBEDO = mix(vec3(0.03, 0.045, 0.06), vec3(0.62, 0.70, 0.70), weiss);
	ALPHA = mix(0.42, 0.88, weiss) * (1.0 - loch);
	ROUGHNESS = mix(0.06, 0.65, weiss);
	SPECULAR = 0.6;
}
