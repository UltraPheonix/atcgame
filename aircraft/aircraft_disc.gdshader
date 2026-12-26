shader_type spatial;
// Propeller blur disc. UV2.y = radius 0..1.
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_schlick_ggx;
uniform float strength = 0.0;
uniform float phase = 0.0;
varying float r; varying vec2 q;
void vertex() { r = UV2.y; q = VERTEX.xy; }
void fragment() {
	float a = atan(q.y, q.x); float s = 0.5 + 0.5 * cos(a * 6.0 + phase);
	float tip = smoothstep(0.91, 0.93, r) * (1.0 - smoothstep(0.985, 1.0, r));
	ALBEDO = mix(vec3(0.045, 0.047, 0.052), vec3(0.62, 0.50, 0.10), tip); ROUGHNESS = 0.5;
	ALPHA = strength * (0.10 + 0.13 * s * s) * mix(1.25, 0.8, r) * smoothstep(0.10, 0.16, r) * (1.0 - smoothstep(0.985, 1.0, r)) + strength * tip * 0.10;
}
