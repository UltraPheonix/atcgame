shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// Bridge, cranes, lighthouse, turbines, ships: vertex colours (sRGB) and nothing fancy.
#include "res://world/land_common.gdshaderinc"
#include "res://world/relief.gdshaderinc"
global uniform float g_wetness;
uniform float spin = 0.0;   // radians, used by the turbine rotors
varying vec3 vc; varying vec3 rp; varying vec3 rn;
void vertex() {
	rp = VERTEX; rn = NORMAL; vc = pow(COLOR.rgb, vec3(2.2)); if (abs(spin) > 0.0) { float a = spin * (0.9 + 0.2 * INSTANCE_CUSTOM.x) + INSTANCE_CUSTOM.x * 6.28; float c = cos(a), s = sin(a); VERTEX.xy = vec2(c * VERTEX.x - s * VERTEX.y, s * VERTEX.x + c * VERTEX.y); NORMAL.xy = vec2(c * NORMAL.x - s * NORMAL.y, s * NORMAL.x + c * NORMAL.y); }
	v_sun = cloud_shade((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
}
void fragment() { // plates with joints, streaks down the sides, gloss that varies
	float u = abs(rn.x) > abs(rn.z) ? rp.z : rp.x; float px = max(length(dFdx(rp)), length(dFdy(rp))); float side = 1.0 - smoothstep(0.4, 0.8, abs(rn.y)); vec2 id = floor(vec2(u / 3.1, rp.y / 2.6)); float j = max(rl_line(u, 3.1, 0.05, px), rl_line(rp.y, 2.6, 0.05, px)) * side;
	vec3 c = vc * (0.94 + 0.12 * rl_hash(id) * rl_fade(2.0, px)) * (1.0 - 0.30 * j * rl_fade(3.0, px)); c = mix(c, vec3(0.16, 0.085, 0.045), 0.26 * side * rl_streak(u, mod(-rp.y, 5.2), 4.0, 3.0) * rl_fade(1.0, px));
	ALBEDO = c * (1.0 - 0.2 * g_wetness); ROUGHNESS = mix(0.68 + 0.16 * rl_hash(id + 5.0), 0.4, g_wetness); SPECULAR = 0.4;
}
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * LIGHT_COLOR * ATTENUATION / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0); }
