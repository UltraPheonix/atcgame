shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
uniform float amount = 0.0;
float h21(vec2 p) { vec3 a = fract(vec3(p.xyx) * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() { NORMAL = vec3(0.0, 1.0, 0.0); }
void fragment() { // UV.x across, UV.y along the flow; COLOR.r = 1 for the wing sheet, 0 for vortex ribbons
	float x = abs(UV.x - 0.5) * 2.0; float n = vn(vec2(UV.x * 7.0, UV.y * 9.0 - TIME * 9.0)) * 0.6 + vn(vec2(UV.x * 17.0, UV.y * 22.0 - TIME * 16.0)) * 0.4;
	float a = COLOR.r > 0.5 ? smoothstep(1.0, 0.6, x) * smoothstep(0.0, 0.12, UV.y) * pow(max(1.0 - UV.y, 0.0), 1.4) * smoothstep(0.25, 0.8, n) * 0.55 : exp(-x * x * 5.0) * smoothstep(0.0, 0.02, UV.y) * pow(max(1.0 - UV.y, 0.0), 1.2) * (0.6 + 0.4 * n) * 0.55;
	ALBEDO = vec3(0.92); ALPHA = a * amount; ROUGHNESS = 1.0;
}
