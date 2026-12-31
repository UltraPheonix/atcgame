shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, world_vertex_coords, fog_disabled, shadows_disabled;
// `way`: how far the wind has carried the drops, added up in weather_fx.gd.
// Falling rain: thousands of streaks wrapped round the camera, never inside the tower.
global uniform float g_tower_y;
uniform float t = 0.0; uniform vec2 way = vec2(0.0); uniform float rate = 0.5; uniform vec2 wind = vec2(4.0, 0.0); uniform vec3 light = vec3(0.6);
varying float v_a; varying vec2 v_q;
void vertex() {
	vec3 box = vec3(56.0, 34.0, 56.0); float sp = mix(7.5, 10.5, UV2.x); vec3 vel = vec3(wind.x * 0.75, -sp, wind.y * 0.75);
	vec3 p = VERTEX + (vec3(way.x, -sp * t, way.y) - CAMERA_POSITION_WORLD) / box; p = (fract(p) - 0.5) * box + CAMERA_POSITION_WORLD;
	vec3 V = CAMERA_POSITION_WORLD - p; float d = length(V); V /= d; vec3 dir = normalize(vel); vec3 s = normalize(cross(dir, V)); float px = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float w = 0.0035; float hw = max(w, px * 0.7); float len = 0.22 + 0.24 * UV2.x;
	v_a = clamp(w / hw, 0.12, 1.0) * smoothstep(0.8, 3.0, d) * smoothstep(28.0, 17.0, d) * step(UV2.y, 0.12 + 0.88 * rate);
	float y = p.y - g_tower_y; vec2 h = p.xz - vec2(0.0, 95.0); bool inside = dot(h, h) < 11.5 * 11.5 && y > 42.5 && y < 60.0 || dot(h, h) < 64.0 && y < 44.0; if (inside || p.y < 0.0) v_a = 0.0;
	v_q = UV * 2.0 - 1.0; VERTEX = p + (v_a > 0.0 ? s * v_q.x * hw + dir * v_q.y * len : vec3(0.0));
}
void fragment() { ALBEDO = light * 1.35; ALPHA = v_a * 0.42 * (1.0 - v_q.y * v_q.y) * (1.0 - abs(v_q.x) * 0.5); }
