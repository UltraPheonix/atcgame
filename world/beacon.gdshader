shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, world_vertex_coords, fog_disabled, shadows_disabled;
// Lighthouse: two turning beams, one flash about every six seconds as a beam sweeps past the viewer.
global uniform float g_night;
global uniform float g_visibility_m;
uniform float t = 0.0;
varying flat vec3 v_c;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; vec3 d = CAMERA_POSITION_WORLD - o; float dist = length(d); vec3 f = d / dist; vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f)); vec3 u = cross(f, r); float a = t * 0.5236; vec2 b = vec2(cos(a), sin(a));
	float al = abs(dot(normalize(f.xz), b)); float fl = exp((al - 1.0) * 420.0) + 0.035 * exp((al - 1.0) * 14.0) + 0.010; float px = 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); float R = 1.5 + 13.0 * sqrt(fl); float rr = max(R, px * 2.0);
	float on = smoothstep(0.15, 0.5, g_night + clamp(0.5 - g_visibility_m / 12000.0, 0.0, 0.5)); v_c = vec3(1.0, 0.95, 0.82) * fl * 7.0 * on * exp(-dist * 2.0 / g_visibility_m); if (on < 0.01) rr = 0.0;
	VERTEX = o + (r * (UV.x - 0.5) + u * (0.5 - UV.y)) * 2.0 * rr * 1.8 + f * 6.0;
}
void fragment() { float q = length(UV - 0.5) * 2.0; ALBEDO = v_c * (exp(-q * q * 26.0) + 0.05 * exp(-q * q * 4.0) * (1.0 - q)); ALPHA = 1.0; }
