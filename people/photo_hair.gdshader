shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
// Hair, lashes and the glass of spectacles of the co-workers: cut out of a picture with soft, steady edges.
#include "res://people/light.gdshaderinc"
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float glass = 0.0;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	vec4 t = texture(tex_a, UV); vec3 nn = FRONT_FACING ? NORMAL : -NORMAL; NORMAL = nn;
	float a = clamp((t.a - 0.42) / max(fwidth(t.a), 0.06) + 0.5, 0.0, 1.0);      // the edge stays one pixel wide at every distance
	ALPHA = a; ALPHA_SCISSOR_THRESHOLD = 0.5; ALPHA_ANTIALIASING_EDGE = 0.3; ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tex_a, 0));
	ALBEDO = t.rgb; ROUGHNESS = mix(0.55, 0.15, glass); SPECULAR = mix(0.25, 0.6, glass);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(nn, 0.0)).xyz); vec3 e = inside_light(wn, COLOR.rgb, vec3(0.9, 1.0, 1.05)); IRRADIANCE = vec4(e, 1.0); AO = COLOR.b; AO_LIGHT_AFFECT = 0.4;
	vec3 T = normalize((INV_VIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz); vec3 V = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); vec3 L = normalize(window + vec3(0.0, 0.55, 0.0) + wn * 0.35);
	float th = dot(normalize(T + wn * (t.g - 0.3) * 0.4), normalize(L + V)); float s = sqrt(max(0.0, 1.0 - th * th)); EMISSION = (sky_l * level.r + room_l * level.g * 0.5) * COLOR.b * (pow(s, 60.0) * 0.05 + pow(s, 14.0) * 0.10 * t.rgb) * (1.0 - glass);
}
