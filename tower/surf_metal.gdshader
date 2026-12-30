shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Brushed metal, scratches along u.
#define METAL
#include "res://tower/surf.gdshaderinc"
