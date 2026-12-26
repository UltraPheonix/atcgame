shader_type spatial;
// Shimmer behind running jet engines: bends the picture behind it. Only drawn for a few near aircraft on high quality.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear; uniform float amount = 0.0;
float h21(vec2 p) { vec3 a = fract(vec3(p.xyx) * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0; float a = smoothstep(1.0, 0.3, x) * smoothstep(0.0, 0.05, UV.y) * pow(max(1.0 - UV.y, 0.0), 1.2) * amount;
	vec2 p = vec2(UV.x * 5.0, UV.y * 16.0 - TIME * 11.0); vec2 n = vec2(vn(p), vn(p + 31.7)) - 0.5; float size = 0.10 / max(-VERTEX.z, 1.0) * PROJECTION_MATRIX[1][1];
	ALBEDO = textureLod(screen, SCREEN_UV + n * size * a * 2.6, 0.0).rgb; ALPHA = clamp(a * 3.0, 0.0, 1.0);
}
