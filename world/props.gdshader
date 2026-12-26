shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// Bridge, cranes, lighthouse, turbines, ships: vertex colours (sRGB) and nothing fancy.
#include "res://world/land_common.gdshaderinc"
global uniform float g_wetness;
uniform float spin = 0.0;   // radians, used by the turbine rotors
varying vec3 vc;
void vertex() {
	vc = pow(COLOR.rgb, vec3(2.2)); if (abs(spin) > 0.0) { float a = spin * (0.9 + 0.2 * INSTANCE_CUSTOM.x) + INSTANCE_CUSTOM.x * 6.28; float c = cos(a), s = sin(a); VERTEX.xy = vec2(c * VERTEX.x - s * VERTEX.y, s * VERTEX.x + c * VERTEX.y); NORMAL.xy = vec2(c * NORMAL.x - s * NORMAL.y, s * NORMAL.x + c * NORMAL.y); }
	v_sun = cloud_shade((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
}
void fragment() { ALBEDO = vc * (1.0 - 0.2 * g_wetness); ROUGHNESS = mix(0.75, 0.4, g_wetness); SPECULAR = 0.4; }
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * LIGHT_COLOR * ATTENUATION / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0); }
