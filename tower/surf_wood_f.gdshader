shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Oak: grain along u; faces with v above 7.9 show the sawn end (tools/make_grain.py). Several of a family in one mesh (tools/make_merge.py).
#define WOOD
#define FAMILY
#include "res://tower/surf.gdshaderinc"
