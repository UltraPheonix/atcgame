shader_type spatial;
// Every aircraft and vehicle lamp in one draw. Instance custom: x = real size m, y = smallest size in pixels, z = brightness, w = streak.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 c; varying vec2 q; varying float streak;
void vertex() {
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0); float dist = max(length(v.xyz), 0.1);
	float px = 2.0 * dist / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float s = max(INSTANCE_CUSTOM.x * 1.6, INSTANCE_CUSTOM.y * 3.2 * abs(px)); // only the inner third is bright
	v.xyz *= 1.0 - min(0.5, 0.9 / dist); // clear of its own lens
	q = VERTEX.xy * 2.0; v.xy += VERTEX.xy * s * vec2(1.0 + INSTANCE_CUSTOM.w * 1.6, 1.0);
	POSITION = PROJECTION_MATRIX * v; c = vec4(COLOR.rgb, INSTANCE_CUSTOM.z); streak = INSTANCE_CUSTOM.w;
}
void fragment() {
	float r = length(q); if (r > 1.0 || c.a <= 0.0005) discard;
	float e = 1.0 - smoothstep(0.65, 1.0, r);
	float core = exp(-r * r * 38.0) * 3.0; float halo = (exp(-r * r * 7.0) * 0.30 + 0.018 / (r * r * 9.0 + 0.10)) * e;
	ALBEDO = (mix(c.rgb, vec3(1.0), 0.65 * exp(-r * r * 60.0)) * core + c.rgb * halo) * c.a; ALPHA = 1.0;
}
