shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, world_vertex_coords, fog_disabled, shadows_disabled;
// Street lamps, windows of far farms, red obstruction lights: soft points that keep their brightness when they shrink below a pixel.
global uniform float g_night;
global uniform float g_visibility_m;
uniform float t = 0.0;
varying flat vec3 v_c; varying flat float v_core;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float size = length(MODEL_MATRIX[0].xyz); vec3 d = CAMERA_POSITION_WORLD - o; float dist = length(d); vec3 f = d / dist; vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f)); vec3 u = cross(f, r);
	bool red = COLOR.a > 0.5; float on = red ? smoothstep(0.05, 0.4, g_night + 0.25) : smoothstep(0.30, 0.62, g_night + COLOR.g * 0.08);
	if (red) on *= 0.25 + 0.75 * smoothstep(-0.2, 0.7, sin(t * 2.1 * (0.96 + 0.08 * fract(COLOR.a)) + floor(COLOR.a * 7.0)));
	float px = 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); float vis = exp(-dist * 2.4 / g_visibility_m); float murk = clamp(1.0 - g_visibility_m / 9000.0, 0.0, 1.0);
	float R = size * (0.55 + murk * 2.5) + min(dist * 0.00035, 1.6); float rr = max(R, px * 1.5); float twinkle = 1.0 + 0.16 * sin(t * (5.0 + fract(o.x) * 4.0) + o.z) * smoothstep(3000.0, 9000.0, dist);
	float e = (red ? 2.6 : 2.0) * on * vis * twinkle * (R * R) / (rr * rr) * mix(1.0, 0.45, murk) * (0.55 + 2600.0 / (dist + 1400.0)); v_c = COLOR.rgb * e; v_core = 1.0;
	if (e < 0.0025) rr = 0.0;
	VERTEX = o + (r * (UV.x - 0.5) + u * (0.5 - UV.y)) * 2.0 * rr * 1.6 + f * min(3.0, dist * 0.01);
}
void fragment() { float q = length(UV - 0.5) * 2.0; float g = exp(-q * q * 7.0) + 0.10 * max(0.0, 1.0 - q) * (1.0 - q); ALBEDO = v_c * g; ALPHA = 1.0; }
