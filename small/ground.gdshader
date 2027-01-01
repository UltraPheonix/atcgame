shader_type spatial;
// The island of the small airport: mown grass with drier patches, stones where it falls to the water. Laid on from above in metres of the world, two sizes of every picture so that none repeats.
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D turf_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D straw_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 mid = vec3(0.0);            // the middle of the runway in the world
global uniform float g_wetness;
varying vec3 w; varying float up;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; up = NORMAL.y; TANGENT = vec3(1.0, 0.0, 0.0); BINORMAL = vec3(0.0, 0.0, 1.0); }
vec3 two(sampler2D t, vec2 p, float size, float k) { return mix(texture(t, p / size).rgb, texture(t, (mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p) / (size * 3.7)).rgb, k); }
void fragment() {
	vec2 p = w.xz; vec2 q = p - mid.xz; float big = texture(noise, p / 610.0).r, mean_ = texture(noise, p / 97.0).g, fine = texture(noise, p / 19.0).r;
	float n = big * 0.5 + mean_ * 0.3 + fine * 0.2;
	float dry = smoothstep(0.40, 0.66, n);
	float mown = abs(q.y) < 62.0 || (q.y > 62.0 && q.y < 245.0 && abs(q.x - 90.0) < 260.0) ? 1.0 : 0.0;
	float lane = mown * (smoothstep(0.45, 0.55, abs(fract(q.y / 14.0) - 0.5) * 2.0) - 0.5) * 0.10;       // the mower went there and back
	vec3 g = two(turf_a, p, 2.6, 0.45), s = two(straw_a, p, 3.1, 0.45);
	vec3 c = mix(g * vec3(0.088, 0.120, 0.034), s * vec3(0.205, 0.180, 0.085), dry * 0.50 + 0.10) * 4.6; c *= (0.74 + 0.52 * n) * (1.0 + lane);        // the pictures are grey, 0.216 on average
	float stone = smoothstep(-0.9, -2.1, w.y - mid.y + (fine - 0.5) * 1.4);
	vec3 st = two(stone_a, p, 3.4, 0.35) * 4.6 * mix(vec3(0.185, 0.165, 0.130), vec3(0.060, 0.060, 0.048), smoothstep(-5.0, -5.9, w.y - mid.y + (fine - 0.5) * 0.7));
	ALBEDO = mix(c, st, stone) * (1.0 - 0.3 * g_wetness);
	NORMAL_MAP = mix(texture(turf_n, p / 2.6).rgb, texture(stone_n, p / 3.4).rgb, stone); NORMAL_MAP_DEPTH = mix(0.6, 1.3, stone) * clamp(1.4 - length(VERTEX) / 400.0, 0.0, 1.0);
	ROUGHNESS = mix(0.95, mix(0.85, 0.45, smoothstep(-5.0, -5.9, w.y - mid.y)), stone); SPECULAR = 0.25;
}
