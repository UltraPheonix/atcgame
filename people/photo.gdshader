shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Skin and clothes of the co-workers: photographs of real people (Microsoft Rocketbox, MIT), lit by the light of the tower room.
// COLOR: r open to the windows, g to the ceiling, b all round, a how much the spot shines.
#include "res://people/light.gdshaderinc"
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float skin = 0.0;            // 1 = the head: soft edges of the light, red where it shines through
uniform float bright = 1.0;
instance uniform float sit = 0.0;
instance uniform vec4 mood = vec4(0.0);       // x: flushed (stress), y: tired
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	vec3 c = texture(tex_a, UV).rgb * bright; float red = clamp((c.r - c.b) * 3.0, 0.0, 1.0) * skin;      // eyes and hair in the picture of the head are not skin
	c = mix(c, c * vec3(1.08, 0.86, 0.82), mood.x * 0.5 * red); ALBEDO = c;
	vec3 n = texture(tex_n, UV).rgb; NORMAL_MAP = vec3(n.x, n.y, 1.0); NORMAL_MAP_DEPTH = mix(1.0, 0.8, skin);
	vec2 q = n.xy * 2.0 - 1.0; vec3 px = normalize(TANGENT * q.x + BINORMAL * q.y + NORMAL * sqrt(max(1.0 - dot(q, q), 0.05))); vec3 wn = normalize((INV_VIEW_MATRIX * vec4(px, 0.0)).xyz);
	float shine = COLOR.a; ROUGHNESS = mix(clamp(0.96 - shine * 0.9, 0.38, 0.95), clamp(0.62 - shine * 0.25, 0.36, 0.7), skin); SPECULAR = mix(0.28 + shine * 0.3, 0.38, skin);
	vec3 e = inside_light(wn, COLOR.rgb, mix(vec3(0.94, 1.0, 1.03), vec3(0.72, 1.02, 1.12), skin)); IRRADIANCE = vec4(e, 1.0);
	AO = clamp(COLOR.b * 1.2, 0.0, 1.0); AO_LIGHT_AFFECT = 0.25;
	float v = clamp(dot(px, VIEW), 0.0, 1.0); EMISSION = c * e * pow(1.0 - v, 3.0) * (1.0 - skin) * (1.0 - shine) * 0.30 + sky_l * level.r * pow(1.0 - v, 4.0) * 0.10 * skin * COLOR.b;      // the fine hairs of cloth and skin catch light at the edge
	BACKLIGHT = vec3(red * 0.6, 0.0, 0.0);
}
float ggx(float nh, float r) { float a = r * r; float d = nh * nh * (a * a - 1.0) + 1.0; return a * a / (3.14159 * d * d); }
void light() {
	float nl = dot(NORMAL, LIGHT); vec3 h = normalize(LIGHT + VIEW); float nh = clamp(dot(NORMAL, h), 0.0, 1.0); float vh = clamp(dot(VIEW, h), 0.0, 1.0); float nv = clamp(dot(NORMAL, VIEW), 0.05, 1.0); float s0 = BACKLIGHT.r / 0.6;
	vec3 w = vec3(0.32, 0.14, 0.09) * s0; DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp((vec3(nl) + w) / ((1.0 + w) * (1.0 + w)), 0.0, 1.0) / 3.14159;
	float s = mix(ggx(nh, ROUGHNESS), ggx(nh, ROUGHNESS * 0.62), 0.3 * s0); float f = 0.03 + 0.97 * pow(1.0 - vh, 5.0); float c = clamp(nl, 0.0, 1.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * SPECULAR_AMOUNT * s * f * c / (4.0 * max(mix(c * nv, 1.0, 0.18), 0.08));
}
