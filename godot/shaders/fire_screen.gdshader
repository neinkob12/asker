// Flammen am Bildrand (Auftrag 66): der Spieler steht im Feuer oder seine Kleidung brennt.
shader_type canvas_item;

uniform sampler2D noise : filter_linear, repeat_enable;
uniform float amount = 0.0;

void fragment() {
	vec2 p = UV;
	float n = texture(noise, vec2(p.x * 1.3, p.y * 0.8 + TIME * 0.75)).r * 0.6 + texture(noise, vec2(p.x * 2.9 + 0.4, p.y * 1.7 + TIME * 1.35)).r * 0.4;
	float edge = max(1.0 - p.y, 0.0);
	float side = abs(p.x - 0.5) * 2.0;
	float low = smoothstep(0.30, 0.0, edge + (1.0 - side) * 0.10);           // unten am meisten, an den Seiten hoch
	float rim = smoothstep(0.80, 1.05, side) * smoothstep(1.0, 0.25, edge);
	float f = smoothstep(0.72, 1.25, n + (low * 0.62 + rim * 0.5) * amount) * smoothstep(0.0, 0.25, low + rim);
	vec3 c = mix(vec3(0.75, 0.13, 0.01), vec3(1.0, 0.62, 0.18), smoothstep(0.25, 0.9, f));
	float red = (0.05 + 0.10 * low) * amount;
	COLOR = vec4(mix(vec3(0.9, 0.22, 0.03), c, clamp(f * 2.0, 0.0, 1.0)), clamp(f * 0.75 + red, 0.0, 0.7));
}
