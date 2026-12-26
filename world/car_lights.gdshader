shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, world_vertex_coords, fog_disabled, shadows_disabled;
// Head and tail lights: one quad per car, white coming, red going.
global uniform float g_night;
global uniform float g_visibility_m;
#include "res://world/cars.gdshaderinc"
varying flat vec3 v_c;
void vertex() {
	vec3 o, fw, rt; car_frame(INSTANCE_CUSTOM, o, fw, rt); o.y += 0.8; vec3 d = CAMERA_POSITION_WORLD - o; float dist = length(d); vec3 f = d / dist; float facing = dot(f, fw);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f)); vec3 u = cross(f, r); float px = 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); float murk = clamp(1.0 - g_visibility_m / 9000.0, 0.0, 1.0);
	float on = max(smoothstep(0.12, 0.40, g_night), murk * 0.7); float R = 0.8 + dist * 0.0003; float rr = max(R, px * 1.5); float vis = exp(-dist * 2.4 / g_visibility_m);
	vec3 c = facing > 0.0 ? vec3(1.0, 0.93, 0.80) * (0.35 + 3.2 * pow(facing, 3.0)) : vec3(1.0, 0.05, 0.02) * (0.25 + 0.75 * -facing); v_c = c * on * vis * (R * R) / (rr * rr) * (0.55 + 2600.0 / (dist + 1400.0)); if (on < 0.01) rr = 0.0;
	VERTEX = o + fw * (facing > 0.0 ? 2.0 : -2.0) + (r * (UV.x - 0.5) * 1.35 + u * (0.5 - UV.y)) * 2.0 * rr * 1.6;
}
void fragment() { float q = length(UV - 0.5) * 2.0; ALBEDO = v_c * exp(-q * q * 7.0); ALPHA = 1.0; }
