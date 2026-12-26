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
float hash2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; strand = (MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz; }
void fragment() {
	vec3 nn = FRONT_FACING ? NORMAL : -NORMAL; vec4 t = texture(tex, UV); float rnd = UV2.x; float cover = t.a; vec3 col = mix(color, color2, clamp(smoothstep(0.35, 0.95, fract(rnd * 7.31)) * 0.75 + (t.r - 0.75) * 0.6, 0.0, 1.0));
	float shade = mix(0.45, 1.05, t.r) * mix(0.55, 1.0, t.g);
	if (rnd > 2.5) { cover = texture(lash, vec2(UV.x, 1.0 - UV.y)).r; shade = 0.55; col = color; }
	else if (rnd > 1.5) { vec2 g = UV * 1000.0; vec2 c = floor(g); vec2 q = fract(g) - 0.5; float h = hash2(c + 317.0) * smoothstep(0.62, 0.28, length(q)); float layer = UV2.y; cover = layer < 0.03 ? 1.0 : smoothstep(layer - 0.06, layer + 0.06, h * 1.02); shade = 0.42 + 0.75 * layer + 0.22 * h; col = mix(color, color2, h * 0.4); }
	ALPHA = cover; ALPHA_SCISSOR_THRESHOLD = 0.42; ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(1024.0, 512.0);
	ALBEDO = col * shade * (0.80 + 0.40 * COLOR.a); NORMAL = nn; ROUGHNESS = 0.5; SPECULAR = 0.0;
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
