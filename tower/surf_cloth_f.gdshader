shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Woven and needled things: chairs, curtains, felt, rugs. Several of a family in one mesh (tools/make_merge.py).
#define CLOTH
#define FAMILY
#include "res://tower/surf.gdshaderinc"
