shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, world_vertex_coords, fog_disabled, shadows_disabled;
uniform float power = 1.0;
varying float v_e; varying float v_x;
void vertex() { vec3 V = CAMERA_POSITION_WORLD - VERTEX; float d = length(V); vec3 s = normalize(cross(NORMAL, V)); float px = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); float r = max(COLOR.g * 1.8, px * (0.5 + 0.7 * COLOR.g)) * 3.0; v_x = COLOR.r * 2.0 - 1.0; v_e = COLOR.g; VERTEX += s * v_x * r; }
void fragment() { float k = exp(-v_x * v_x * 26.0) + 0.10 * (1.0 - abs(v_x)) * (1.0 - abs(v_x)); ALBEDO = vec3(0.80, 0.86, 1.0) * k * power * v_e * 6.0; ALPHA = 1.0; }
