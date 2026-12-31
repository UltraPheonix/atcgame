shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, world_vertex_coords, fog_disabled, shadows_disabled;
// Snowflakes, same wrapping trick as rain.gdshader but slow and wandering.
global uniform float g_tower_y;
uniform float t = 0.0; uniform vec2 way = vec2(0.0); uniform float rate = 0.5; uniform vec3 light = vec3(0.6);
varying float v_a; varying vec2 v_q;
void vertex() {
	vec3 box = vec3(50.0, 30.0, 50.0); vec3 w = vec3(sin(t * 1.3 + UV2.x * 40.0), 0.0, cos(t * 1.1 + UV2.y * 40.0)) * 0.35;
	vec3 p = (fract(VERTEX + (vec3(way.x, -mix(1.0, 1.9, UV2.x) * t, way.y) + w - CAMERA_POSITION_WORLD) / box) - 0.5) * box + CAMERA_POSITION_WORLD; vec3 V = CAMERA_POSITION_WORLD - p; float d = length(V); V /= d; vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), V)); vec3 u = cross(V, r);
	float px = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); float R = mix(0.008, 0.018, UV2.y); float hw = max(R, px * 0.8); v_a = clamp(R * R / (hw * hw), 0.10, 1.0) * smoothstep(0.6, 2.0, d) * smoothstep(25.0, 14.0, d) * step(UV2.y, 0.15 + 0.85 * rate);
	float y = p.y - g_tower_y; vec2 h = p.xz - vec2(0.0, 95.0); if (dot(h, h) < 11.5 * 11.5 && y > 42.5 && y < 60.0 || dot(h, h) < 64.0 && y < 44.0 || p.y < 0.0) v_a = 0.0;
	v_q = UV * 2.0 - 1.0; VERTEX = p + (v_a > 0.0 ? (r * v_q.x + u * v_q.y) * hw : vec3(0.0));
}
void fragment() { ALBEDO = light * 1.5; ALPHA = v_a * smoothstep(1.0, 0.3, length(v_q)); }
