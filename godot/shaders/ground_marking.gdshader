// Farbstriche auf der Fahrbahn: der Boden-Shader mit ausgestanzten, abgeriebenen Stellen (siehe `ground.gdshaderinc`).
shader_type spatial;
render_mode cull_back;

#define GROUND_CUTOUT
#include "ground.gdshaderinc"
