shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
// Small transparent things: glass panels of the balustrade, carafes, the water bottle.
uniform vec4 tint : source_color = vec4(0.6, 0.7, 0.7, 0.10);
uniform vec3 light = vec3(0.3);
void fragment() {
	float fr = 0.04 + 0.9 * pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 5.0);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.05;
	EMISSION = tint.rgb * tint.a * light;
	ALPHA = clamp(tint.a + fr * 0.6, 0.0, 1.0);
}
