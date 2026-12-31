shader_type spatial;
// Fake pool of lamplight on the ground.
render_mode blend_add, depth_draw_never, unshaded, shadows_disabled;
global uniform float g_night;
uniform float fog_day = 0.0;      // 1 = the lamps burn by day, in thick fog
uniform vec3 tint = vec3(1.0, 0.70, 0.40);
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float n = max(smoothstep(0.35, 0.8, g_night), fog_day * 0.5);
	if (n < 0.01) discard;
	// a lamp 9 m up over a 32 m disc: inverse square and slant, faded out at the rim
	float x = r * 32.0 / 9.0;
	ALBEDO = tint * 0.105 * n * pow(1.0 + x * x, -1.35) * (1.0 - smoothstep(0.55, 1.0, r));
}
