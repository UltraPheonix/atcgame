shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, unshaded;
// Tinted see-through roller shade: a neutral grey film with a faint weave.
uniform vec3 sky_l = vec3(0.5);
void fragment() {
	float w = 0.5 + 0.25 * sin(UV.x * 6200.0) + 0.25 * sin(UV.y * 3200.0);
	float seam = smoothstep(0.004, 0.0, abs(fract(UV.x * 3.0) - 0.5) / 3.0);
	ALBEDO = sky_l * vec3(0.030, 0.034, 0.038) * (1.0 + 0.0 * w);
	ALPHA = 0.80 + 0.08 * seam;
}
