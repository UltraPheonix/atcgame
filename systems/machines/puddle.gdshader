shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
// Water on the floor of the plant hall. amount 0..1 lets it creep outwards; rings where the drops fall.
uniform float amount = 0.0;
uniform float clock = 0.0;
uniform float dripping = 0.0;
uniform vec3 light = vec3(0.4);
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0; float r = length(p) + (n(UV * 5.0) - 0.5) * 0.55 + (n(UV * 13.0) - 0.5) * 0.16; float reach = sqrt(amount) * 0.86;
	float a = smoothstep(reach, reach - 0.05, r); float rim = smoothstep(reach - 0.10, reach - 0.02, r) * a;
	float d = length(p); float w = sin(d * 70.0 - clock * 9.0) * exp(-d * 6.0) * dripping;
	NORMAL_MAP = vec3(0.5 + normalize(p + 1e-4) * w * 0.10 + rim * normalize(p + 1e-4) * 0.12, 1.0); NORMAL_MAP_DEPTH = 1.0;
	ALBEDO = vec3(0.045, 0.05, 0.052); ROUGHNESS = 0.03; SPECULAR = 0.65; METALLIC = 0.0; IRRADIANCE = vec4(light, 1.0); ALPHA = a * 0.62;
}
