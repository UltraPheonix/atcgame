shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Interior surfaces without a direction: paint, plastic, rubber, laminate, leather, prints.
#include "res://tower/surf.gdshaderinc"
