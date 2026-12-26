shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
// Teeth (UV2.x = 0) and tongue (1)
#include "res://people/light.gdshaderinc"
instance uniform float open = 0.0;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	ALBEDO = mix(vec3(0.60, 0.55, 0.46), vec3(0.42, 0.13, 0.12), step(0.5, UV2.x)); ROUGHNESS = 0.32; SPECULAR = 0.4;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(normalize(NORMAL), 0.0)).xyz); IRRADIANCE = vec4(inside_light(wn, COLOR.rgb * (0.25 + 0.75 * open) + 0.03, vec3(0.8, 1.1, 1.2)), 1.0); AO = 0.35; AO_LIGHT_AFFECT = 0.5;
}
