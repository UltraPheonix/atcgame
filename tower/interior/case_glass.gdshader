shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled;
// Museum glass: nothing but a faint reflection at the edges.
void fragment() {
	float fr = 0.012 + 0.55 * pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 5.0);
	ALBEDO = vec3(0.0); ROUGHNESS = 0.03; ALPHA = fr;
}
