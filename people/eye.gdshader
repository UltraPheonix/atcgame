shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Eyes. UV = sideways distance from the middle of the iris (0.48 = its edge), UV2.x = how far round the ball.
#include "res://people/light.gdshaderinc"
uniform vec3 iris : source_color = vec3(0.30, 0.42, 0.48);
uniform vec3 iris_in : source_color = vec3(0.45, 0.36, 0.20);
instance uniform float pupil = 0.32;
instance uniform float lids = 0.0;            // how far the lids are closed, for their shadow
varying vec3 ob; varying vec3 vd;
float hash(float n) { return fract(sin(n) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	vec2 p = UV; float r = length(p) / 0.48;
	// the iris lies a little behind the clear front: shift it with the view angle
	vec3 tv = vec3(dot(VIEW, normalize(TANGENT)), dot(VIEW, normalize(BINORMAL)), dot(VIEW, normalize(NORMAL)));
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); vec2 q = p; float ri = length(q) / 0.48;
	float a = atan(q.y, q.x); float fib = 0.55 + 0.45 * n1(a * 22.0 + 60.0) * (0.7 + 0.6 * n1(a * 61.0 + ri * 3.0 + 200.0)); float ring = smoothstep(0.62, 0.99, ri);
	vec3 ic = mix(iris_in, iris, smoothstep(pupil + 0.04, pupil + 0.34, ri + 0.10 * n1(a * 14.0 + 90.0))) * (0.55 + 0.85 * fib) * mix(1.0, 0.24, ring);
	ic *= smoothstep(pupil - 0.03, pupil + 0.04, ri);
	vec3 white = vec3(0.71, 0.665, 0.635); float far_ = smoothstep(0.9, 2.2, length(p * vec2(1.0, 0.7)) / 0.48); white = mix(white, vec3(0.62, 0.42, 0.37), far_ * 0.55);
	float vein = smoothstep(0.90, 0.99, n1(p.y * 34.0 + n1(p.x * 9.0) * 7.0 + 30.0)) * smoothstep(1.2, 2.2, r); white = mix(white, vec3(0.60, 0.25, 0.22), vein * 0.35);
	float edge = smoothstep(0.93, 1.07, r); ALBEDO = mix(ic, white, edge);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(normalize(NORMAL), 0.0)).xyz);
	// shadow of the upper lid and the corners
	float sh = mix(0.30, 1.0, smoothstep(0.62 - lids * 1.2, -0.05 - lids * 0.9, p.y)) * mix(1.0, 0.55, smoothstep(0.55, 1.05, abs(p.x)));
	vec3 bowl = mix(wn, normalize(wn + vec3(0.0, -0.5, 0.0) + vec3(p.x, p.y, 0.0) * -0.4), 1.0 - edge);
	IRRADIANCE = vec4(inside_light(bowl, vec3(0.80, 0.45, 0.62) * sh, vec3(0.85, 1.0, 1.05)) * (1.0 + 0.35 * (1.0 - edge)), 1.0);
	ROUGHNESS = mix(0.06, 0.16, edge); SPECULAR = 0.5; AO = sh * 0.7; AO_LIGHT_AFFECT = 0.6;
	vec3 rf = reflect(-vw, normalize(wn + vec3(p, 0.0) * 0.0)); float fr = 0.05 + 0.6 * pow(1.0 - clamp(dot(vw, wn), 0.0, 1.0), 5.0);
	EMISSION = band_light(rf) * fr * mix(1.0, 0.45, edge) * smoothstep(0.55, 0.15, p.y + lids) * 1.5;
}
