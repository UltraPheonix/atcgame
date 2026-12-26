shader_type spatial;
// Fake pool of lamplight on the ground.
render_mode blend_add, depth_draw_never, unshaded, shadows_disabled;
global uniform float g_night;
uniform vec3 tint = vec3(1.0, 0.70, 0.40);
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float n = smoothstep(0.35, 0.8, g_night);
	if (n < 0.01) discard;
	ALBEDO = tint * 0.10 * n * pow(max(0.0, 1.0 - r), 1.7);
}
