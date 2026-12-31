shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, world_vertex_coords, shadows_disabled;
// Low mist: wide soft cards that fade where they meet the ground. INSTANCE_CUSTOM = seed, seed, kind (0 dawn mist, 1 drifting fog bank)
uniform sampler2D noise : filter_linear_mipmap, repeat_enable; uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float t = 0.0; uniform float dawn = 0.0; uniform float bank = 0.0; uniform vec3 light = vec3(0.6); uniform vec2 wind = vec2(1.0, 0.0); uniform vec2 way = vec2(0.0);
varying flat vec3 v_s; varying vec3 v_p; varying float v_w; varying flat float v_floor; varying vec2 v_uv;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float w = length(MODEL_MATRIX[0].xyz), h = length(MODEL_MATRIX[1].xyz); float a = dawn * 0.34;
	if (INSTANCE_CUSTOM.z > 0.5) { vec2 b = vec2(2600.0, 1700.0); o.xz = (fract(o.xz + way / b) - 0.5) * b + vec2(0.0, -330.0); a = bank * 0.42 * smoothstep(0.0, 200.0, 1300.0 - abs(o.x)) * smoothstep(0.0, 150.0, 850.0 - abs(o.z + 330.0)) * smoothstep(90.0, 240.0, distance(o.xz, CAMERA_POSITION_WORLD.xz)); o.y = 0.0; } else o.xz += wind * sin(t * 0.002 + INSTANCE_CUSTOM.x * 6.28) * 60.0;
	vec3 f = CAMERA_POSITION_WORLD - o; f.y = 0.0; f = normalize(f); vec3 r = vec3(f.z, 0.0, -f.x); v_uv = vec2(UV.x, 1.0 - UV.y); v_s = vec3(INSTANCE_CUSTOM.xy, a); VERTEX = o + r * (UV.x - 0.5) * w + vec3(0.0, (1.0 - UV.y) * h, 0.0); if (a < 0.004) VERTEX = o; v_w = w; v_p = VERTEX; v_floor = o.y;
}
void fragment() {
	vec2 q = v_uv; float n = texture(noise, vec2(q.x * v_w / 1500.0 + v_s.x * 7.0 + t * 0.0012, q.y * 0.05 + v_s.y)).r * 0.6 + texture(noise, vec2(q.x * v_w / 420.0 - t * 0.0023, q.y * 0.12 + v_s.x)).r * 0.4;
	float a = smoothstep(0.0, 0.28, q.x) * smoothstep(1.0, 0.72, q.x) * pow(clamp(1.0 - q.y - (n - 0.5) * 0.35 * q.y, 0.0, 1.0), 2.6) * smoothstep(0.15, 0.75, n + 0.25);
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r; vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0); float soft = z <= 0.0 ? 1.0 : clamp((VERTEX.z - v.z / v.w) / 130.0, 0.0, 1.0);
	// the same against the flat ground, worked out rather than sampled: the depth texture is empty on some drivers with MSAA
	vec3 e = v_p - CAMERA_POSITION_WORLD; float ground = v_s.z > 0.0 && e.y < -0.01 ? length(e) * max(v_p.y - v_floor, 0.0) / -e.y : 1e5; soft = min(soft, clamp(ground / 130.0, 0.0, 1.0));
	ALBEDO = light; ALPHA = a * soft * v_s.z;
}
