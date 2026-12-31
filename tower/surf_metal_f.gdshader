shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Brushed metal, scratches along u. Several of a family in one mesh (tools/make_merge.py).
#define METAL
#define FAMILY
#include "res://tower/surf.gdshaderinc"
