shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Scanned things of the cab (tools/make_cab_scans.py): pictures of their own, no repetition.
#define THING
#include "res://tower/surf.gdshaderinc"
