shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Skin: soft edges between light and shadow that turn red, light through ears and fingers, two highlights (skin and a thin film of oil), pores near by.
#include "res://people/light.gdshaderinc"
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;     // rgb colour, a roughness
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_p : filter_linear_mipmap_anisotropic, repeat_enable;     // pores
uniform float dark = 0.0;          // dark skin: less light goes in, highlights show more
uniform float far = 0.0;
instance uniform vec4 mood = vec4(0.0);       // x: flushed (stress), y: tired
varying vec3 geo_n;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; geo_n = NORMAL; }
void fragment() {
	vec4 t = texture(tex_a, UV); vec3 pr = texture(tex_p, UV * vec2(22.0, 11.0)).rgb; float near = (1.0 - far) * smoothstep(2.6, 0.7, length(VERTEX));
	vec3 col = t.rgb * mix(1.0, 0.72 + 0.32 * pr.b, near * 0.5); col = mix(col, col * vec3(1.10, 0.82, 0.78), mood.x * 0.5);
	vec3 n = texture(tex_n, UV).rgb; n.xy = n.xy * 2.0 - 1.0; n.xy += (pr.rg * 2.0 - 1.0) * near * 0.22; NORMAL_MAP = vec3(n.xy * 0.5 + 0.5, 1.0); NORMAL_MAP_DEPTH = 1.0;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(normalize(NORMAL), 0.0)).xyz);
	ALBEDO = col; ROUGHNESS = clamp(t.a, 0.22, 0.95); SPECULAR = 0.36;
	vec3 e = inside_light(wn, COLOR.rgb, vec3(0.70, 1.02, 1.14));
	// light coming through thin places from the far side
	float thin = UV2.y; vec3 through = vec3(1.0, 0.20, 0.09) * thin * (1.0 - 0.6 * dark) * (sky_l * level.r * 0.55 * clamp(0.5 - dot(wn, window) * 0.5, 0.0, 1.0) + room_l * level.g * 0.2);
	IRRADIANCE = vec4(e + through, 1.0);
	float o = clamp(COLOR.b * 1.25, 0.0, 1.0); AO = o * clamp(dot(level, vec3(1.4)) + 0.2, 0.0, 1.0); AO_LIGHT_AFFECT = 0.25;
	float v = clamp(dot(NORMAL, VIEW), 0.0, 1.0); vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz); float gl = pow(1.0 - v, 4.0) * 0.55 + 0.035;
	EMISSION = sky_l * level.r * gl * o * o * (0.28 + 0.25 * dark) * smoothstep(-0.25, 0.45, r.y + 0.1) * (1.0 - ROUGHNESS * 0.7);
}
float ggx(float nh, float r) { float a = r * r; float d = nh * nh * (a * a - 1.0) + 1.0; return a * a / (3.14159 * d * d); }
void light() {
	float nl = dot(NORMAL, LIGHT); vec3 h = normalize(LIGHT + VIEW); float nh = clamp(dot(NORMAL, h), 0.0, 1.0); float vh = clamp(dot(VIEW, h), 0.0, 1.0); float nv = clamp(dot(NORMAL, VIEW), 0.05, 1.0);
	vec3 w = vec3(0.34, 0.15, 0.10) * (1.0 - 0.45 * dark); vec3 d = clamp((vec3(nl) + w) / ((1.0 + w) * (1.0 + w)), 0.0, 1.0);
	float back = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 3.0) + 0.35 * clamp(-nl, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * d / 3.14159;
	DIFFUSE_LIGHT += LIGHT_COLOR * max(ATTENUATION, 0.0) * vec3(0.95, 0.17, 0.07) * UV2.y * back * 0.55 * (1.0 - 0.6 * dark);
	float s = mix(ggx(nh, ROUGHNESS), ggx(nh, ROUGHNESS * 0.62), 0.30); float f = 0.028 + 0.972 * pow(1.0 - vh, 5.0); float c = clamp(nl, 0.0, 1.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * SPECULAR_AMOUNT * s * f * c / (4.0 * max(mix(c * nv, 1.0, 0.18), 0.08));
}
