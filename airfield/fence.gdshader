shader_type spatial;
// Chain-link security fence: real wires up close, a faint veil far away.
render_mode blend_mix, depth_draw_never, cull_disabled;
float cover(float x, float per, float w, float px) {
	float d = abs(mod(x + per * 0.5, per) - per * 0.5);
	float c = clamp(min(d + px * 0.5, w * 0.5) - max(d - px * 0.5, -w * 0.5), 0.0, px) / px;
	return mix(c, w / per, smoothstep(per * 0.3, per * 0.9, px));
}
void fragment() {
	vec2 p = UV; vec2 px = max(fwidth(p), vec2(1e-4));
	float a = max(cover(p.x + p.y, 0.09, 0.008, px.x + px.y), cover(p.x - p.y, 0.09, 0.008, px.x + px.y)) * step(0.45, p.y);
	a = max(a, cover(p.x, 3.0, 0.07, px.x));
	a = max(a, cover(p.y - 0.45, 2.45, 0.05, px.y) * step(p.y, 3.0));
	a = max(a, 0.8 * cover(p.y, 0.15, 0.012, px.y) * step(p.y, 0.45));
	ALBEDO = vec3(0.36, 0.37, 0.37); ALPHA = a; ROUGHNESS = 0.6;
}
