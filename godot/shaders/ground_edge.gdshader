// Bordstein und Rinne der Ferne: der Boden-Shader, der im Umkreis des Betrachters Platz für die einzelnen Steine macht (scripts/curb_stones.gd,
// Auftrag 66). Eigener Shader, damit der übrige Boden ohne `discard` bleibt.
shader_type spatial;
render_mode cull_back;

#define GROUND_EDGE
#include "ground.gdshaderinc"
