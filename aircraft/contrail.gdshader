shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float amount = 1.0; uniform float seed = 0.0; global uniform float g_night;
float h21(vec2 p) { vec3 a = fract(vec3(p.xyx) * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float x = UV.x - 0.5; float w = (vn(vec2(UV.y * 60.0, seed)) - 0.5) * 0.35 * UV.y; x += w; float twin = UV.y < 0.05 ? 0.55 + 0.45 * smoothstep(0.03, 0.10, abs(x)) : 1.0;
	float a = exp(-x * x * 26.0) * smoothstep(0.0, 0.006, UV.y) * pow(max(1.0 - UV.y, 0.0), 0.8) * twin * mix(1.0, 0.55 + 0.75 * vn(vec2(UV.y * 140.0, seed + 4.0)), smoothstep(0.1, 0.5, UV.y));
	ALBEDO = mix(vec3(1.0, 0.985, 0.97), vec3(0.030, 0.034, 0.045), g_night); ALPHA = a * amount * 0.62;
}
