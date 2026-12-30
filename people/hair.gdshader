shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
// Hair: strips of strands with two highlights along the strand. UV2.x: random per lock, 2 = shaved close, 3 = lashes. COLOR.a = lighter or darker lock.
#include "res://people/light.gdshaderinc"
uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_disable;       // r shade, g depth, a cover
uniform sampler2D lash : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 color : source_color = vec3(0.2, 0.13, 0.08);
uniform vec3 color2 : source_color = vec3(0.3, 0.2, 0.12);       // lighter or greyer locks
uniform float shine = 1.0;
uniform float curl = 0.0;
varying vec3 strand;
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); return mix(h1(i), h1(i + 1.0), f * f * (3.0 - 2.0 * f)); }
float hash2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; strand = (MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz; }
void fragment() {
	vec3 nn = FRONT_FACING ? NORMAL : -NORMAL; vec4 t = texture(tex, UV); float rnd = UV2.x; float cover = t.a; vec3 col = mix(color, color2, clamp(smoothstep(0.35, 0.95, fract(rnd * 7.31)) * 0.75 + (t.r - 0.75) * 0.6, 0.0, 1.0));
	float shade = mix(0.45, 1.05, t.r) * mix(0.55, 1.0, t.g);
	if (rnd > 3.5) {       // the closed shape of the hair: strands drawn across it, fading before they flicker, thinning out at the hairline
		float s = UV.x; float w = fwidth(s); float f1 = clamp(1.6 - w * 2600.0, 0.0, 1.0); float f2 = clamp(1.5 - w * 700.0, 0.0, 1.0); float a = UV.y * 14.0;
		float fine = n1(s * 1500.0 + n1(a + s * 60.0) * 2.0) - 0.5; float mid = n1(s * 430.0 + n1(a * 0.6 + s * 30.0) * 1.6 + 40.0) - 0.5; float big = n1(s * 120.0 + 9.0) - 0.5;
		t = vec4(clamp(0.70 + fine * 0.55 * f1 + mid * 0.45 * f2 + big * 0.18, 0.0, 1.0), clamp(0.80 + mid * 0.7 * f2 + big * 0.3, 0.0, 1.0), 0.0, 1.0); cover = smoothstep(0.0, 0.25, UV2.y * 1.25 - n1(s * 900.0 + 70.0) * f1 * 0.9 + 0.05);
		col = mix(color, color2, clamp(0.35 + big * 0.7 + fine * 0.5 * f1 + mid * 0.4 * f2, 0.0, 1.0)); shade = mix(0.55, 1.05, t.r) * mix(0.7, 1.0, t.g); nn = normalize(nn + normalize(TANGENT) * (mid * 0.55 * f2 + big * 0.5)); rnd = 0.5; }
	else if (rnd > 2.5) { cover = texture(lash, vec2(UV.x, 1.0 - UV.y)).r; shade = 0.55; col = color; }
	else if (rnd > 1.5) { vec2 g = UV * 1000.0; vec2 c = floor(g); vec2 q = fract(g) - 0.5; float h = mix(0.5, hash2(c + 317.0) * smoothstep(0.62, 0.28, length(q)), clamp(1.7 - fwidth(UV.x) * 1300.0, 0.0, 1.0)); float layer = UV2.y; cover = smoothstep(layer - 0.10, layer + 0.10, (0.35 + 0.65 * h) * COLOR.a * 1.05); shade = 0.42 + 0.75 * layer + 0.22 * h; col = mix(color, color2, h * 0.4); }
	ALPHA = cover; ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = col * shade * (UV2.x > 1.5 && UV2.x < 2.5 ? 1.0 : 0.80 + 0.40 * COLOR.a); NORMAL = nn; ROUGHNESS = 0.5; SPECULAR = 0.0;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(nn, 0.0)).xyz); vec3 o = COLOR.rgb; vec3 e = inside_light(wn, o, vec3(0.85, 1.0, 1.08)); IRRADIANCE = vec4(e, 1.0); AO = o.b; AO_LIGHT_AFFECT = 0.6;
	// sheen from the windows, along the strands
	vec3 T = normalize((INV_VIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz); vec3 V = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); vec3 L = normalize(window + vec3(0.0, 0.55, 0.0) + wn * 0.35); T = normalize(T + wn * (t.r - 0.72) * 0.55);
	float th = dot(T, normalize(L + V)); float s = sqrt(max(0.0, 1.0 - th * th)); float k = clamp(dot(wn, L) * 0.7 + 0.4, 0.0, 1.0) * step(rnd, 1.5);
	EMISSION = (sky_l * level.r + room_l * level.g * 0.5 + lamp_l * level.b * 0.3) * o.b * k * shine * (pow(s, 90.0) * 0.045 * vec3(1.0) + pow(s, 22.0) * 0.12 * (col + 0.03)) * t.r;
}
void light() {
	vec3 T = normalize(strand + NORMAL * 0.08); float tl = dot(T, LIGHT); float nl = dot(NORMAL, LIGHT); float d = clamp(nl * 0.65 + 0.35, 0.0, 1.0) * mix(1.0, sqrt(max(0.0, 1.0 - tl * tl)), 0.5);
	float through = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 6.0) * 0.9; DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (d + through) / 3.14159;
	vec3 h = normalize(LIGHT + VIEW); float th = dot(T, h); float s = sqrt(max(0.0, 1.0 - th * th)); SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * shine * clamp(nl * 2.0 + 0.4, 0.0, 1.0) * (pow(s, 110.0) * 0.05 + pow(s, 28.0) * 0.10 * color2) * step(UV2.x, 1.5);
}
