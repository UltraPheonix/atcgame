shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The plate behind what one can say: dark, nearly still, with a thin edge; the line one looks at lies a little lighter. All measures in line heights.
uniform vec2 size = vec2(12.0, 8.0);
uniform float row = -9.0;            // middle of the line one looks at, from the top
uniform float show = 1.0;
const float R = 0.42;
float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void fragment() {
	vec2 p = (UV - 0.5) * size; float d = box(p, size * 0.5, R); float w = max(fwidth(d), 0.0001);
	float in_ = 1.0 - smoothstep(-w, 0.0, d); float edge = in_ * smoothstep(-0.07 - w, -0.07, d);
	float y = UV.y * size.y - row; float lit = 1.0 - smoothstep(-w, w, box(vec2(p.x, y), vec2(size.x * 0.5 - 0.22, 0.80), 0.3));
	vec3 c = mix(vec3(0.0035, 0.0048, 0.0060), vec3(0.020, 0.025, 0.030), max(lit, edge));
	ALBEDO = c; ALPHA = in_ * mix(0.78, 0.90, lit) * show;
}
