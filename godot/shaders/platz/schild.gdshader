// Kennzeichen der geparkten Autos: ein Bogen mit 4 × 8 erfundenen Nummern (führende Null, gibt es so nicht), je Auto fest aus seinem Ort.
shader_type spatial;
render_mode cull_back;

#include "../common.gdshaderinc"
#include "teile.gdshaderinc"

uniform sampler2D bogen : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying flat vec2 v_feld;

void vertex() {
	float h = floor(hash21(floor(MODEL_MATRIX[3].xz * 4.0)) * 32.0);
	v_feld = vec2(mod(h, 4.0), floor(h / 4.0));
	if (teil_weg(UV2.y)) {
		VERTEX = vec3(0.0);
	} else if (kaputt > 0.5) {
		VERTEX = verbeult(VERTEX);
	}
}

void fragment() {
	vec2 g = vec2(0.25, 0.125);
	vec3 c = textureGrad(bogen, (v_feld + clamp(UV, 0.002, 0.998)) * g, dFdx(UV) * g, dFdy(UV) * g).rgb;
	ALBEDO = c * 0.92;
	ROUGHNESS = 0.42;
	AO = UV2.x;
}
