shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Carpet tiles laid by the shader.
#define CARPET
#define CLOTH
#include "res://tower/surf.gdshaderinc"
