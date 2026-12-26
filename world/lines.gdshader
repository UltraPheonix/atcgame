shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_never, specular_disabled;
// Stay cables and guy wires: never thinner than a pixel, they fade instead of breaking up. NORMAL = direction, COLOR = side, radius.
#include "res://world/land_common.gdshaderinc"
varying float v_a;
void vertex() {
	vec3 V = normalize(CAMERA_POSITION_WORLD - VERTEX); vec3 s = normalize(cross(NORMAL, V)); float d = length(CAMERA_POSITION_WORLD - VERTEX); float px = d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); float r = max(COLOR.g, px * 0.75); v_a = clamp(COLOR.g / r, 0.0, 1.0);
	v_sun = cloud_shade(VERTEX.xz); VERTEX += s * (COLOR.r > 0.5 ? r : -r); NORMAL = V;
}
void fragment() { ALBEDO = vec3(0.42, 0.43, 0.43); ALPHA = v_a * 0.9; ROUGHNESS = 1.0; }
void light() { DIFFUSE_LIGHT += 0.6 * LIGHT_COLOR * ATTENUATION / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0); }
