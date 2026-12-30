shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Leaves of scanned plants, cut out of their picture.
#define THING
#define LEAF
#include "res://tower/surf.gdshaderinc"
