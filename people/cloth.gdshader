shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Everything a person wears. UV2.x picks the slot (see SLOTS in people/look.gd): its colour, weave, thread size and shine. UV is in metres on cloth.
#include "res://people/light.gdshaderinc"
uniform sampler2DArray weave : filter_linear_mipmap_anisotropic, repeat_enable;    // rg relief, b shade
uniform vec3 colors[18];           // linear
uniform vec4 kinds[18];            // x: weave 0..3, or -1 smooth, -2 ribbed, -3 the ID card  y: tiles per metre  z: roughness  w: fuzz (wool) or metal when below zero
uniform vec3 trim = vec3(0.10, 0.25, 0.45);
uniform float far = 0.0;
instance uniform float sit = 0.0;       // 1 = sitting: the lap is in the shade then
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
float box(vec2 p, vec2 a, vec2 b) { vec2 q = smoothstep(a - 0.004, a + 0.004, p) * (1.0 - smoothstep(b - 0.004, b + 0.004, p)); return q.x * q.y; }
void fragment() {
	int s = int(UV2.x + 0.5); vec3 c = colors[s]; vec4 k = kinds[s]; vec3 nn = FRONT_FACING ? NORMAL : -NORMAL; vec3 n = vec3(0.0, 0.0, 1.0); float fuzz = max(k.w, 0.0); float shade = 1.0; vec2 uv = UV * k.y;
	if (k.x > -0.5) { vec4 w = texture(weave, vec3(uv, k.x)); n.xy = (w.rg * 2.0 - 1.0) * (k.x > 1.5 && k.x < 2.5 ? 0.9 : 0.55); shade = w.b * 1.08; }
	else if (k.x > -2.5 && k.x < -1.5) { float a = uv.x * 6.2832; float fw = clamp(1.0 - fwidth(uv.x) * 1.6, 0.0, 1.0); n.x = -cos(a) * 0.62 * fw; shade = mix(0.86, 0.72 + 0.28 * sin(a), fw); vec4 w = texture(weave, vec3(UV * 25.0, 1.0)); n.xy += (w.rg * 2.0 - 1.0) * 0.3; }
	else if (k.x < -2.5) {
		vec2 p = UV; c = vec3(0.80, 0.81, 0.80); c = mix(c, trim, box(p, vec2(0.0), vec2(1.0, 0.20))); c = mix(c, vec3(0.85), box(p, vec2(0.10, 0.07), vec2(0.62, 0.13)));
		float ph = box(p, vec2(0.24, 0.26), vec2(0.76, 0.66)); c = mix(c, vec3(0.42, 0.52, 0.60), ph); c = mix(c, vec3(0.30, 0.19, 0.13), ph * smoothstep(0.012, 0.009, dot((p - vec2(0.5, 0.42)) * vec2(1.0, 0.85), (p - vec2(0.5, 0.42)) * vec2(1.0, 0.85)))); c = mix(c, vec3(0.10, 0.12, 0.16), ph * smoothstep(0.045, 0.040, dot((p - vec2(0.5, 0.72)) * vec2(1.0, 1.1), (p - vec2(0.5, 0.72)) * vec2(1.0, 1.1))));
		c = mix(c, vec3(0.10), box(p, vec2(0.16, 0.71), vec2(0.84, 0.76)) * step(0.12, fract(p.x * 9.0))); c = mix(c, vec3(0.35), box(p, vec2(0.24, 0.80), vec2(0.76, 0.83)) * step(0.15, fract(p.x * 14.0))); c = mix(c, vec3(0.05), box(p, vec2(0.12, 0.88), vec2(0.88, 0.95)) * step(0.45, fract(p.x * 31.0 + 0.3 * sin(p.x * 80.0))));
	}
	NORMAL = nn; NORMAL_MAP = vec3(n.xy * 0.5 + 0.5, 1.0); NORMAL_MAP_DEPTH = 1.0 - 0.5 * far;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(nn, 0.0)).xyz); vec3 px = normalize(TANGENT * n.x + BINORMAL * n.y + nn); vec3 wp = normalize((INV_VIEW_MATRIX * vec4(px, 0.0)).xyz);
	float v = clamp(dot(nn, VIEW), 0.0, 1.0); float rim = pow(1.0 - v, 3.0) * fuzz;
	ALBEDO = c * shade * (1.0 + rim * 0.55); METALLIC = k.w < 0.0 ? 0.85 : 0.0; ROUGHNESS = k.z; SPECULAR = k.x > -0.5 || k.x < -1.5 ? 0.22 : 0.5;
	vec3 op = COLOR.rgb * mix(1.0, UV2.y, sit); vec3 e = inside_light(wp, op, vec3(0.92, 1.0, 1.04)); IRRADIANCE = vec4(e * (FRONT_FACING ? 1.0 : 0.45), 1.0);
	AO = op.b * clamp(dot(level, vec3(1.4)) + 0.2, 0.0, 1.0); AO_LIGHT_AFFECT = 0.2; EMISSION = c * e * rim * 0.35;
	if (s == 17) { float b = pow(clamp(dot(nn, VIEW), 0.0, 1.0), 2.0); EMISSION += vec3(0.75, 0.78, 0.80) * dot(e, vec3(0.33)) * 0.6 * b; }      // the bright bands of the vests throw light back
}
