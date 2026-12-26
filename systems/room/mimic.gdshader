shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// The raised lines of the painted diagram: they glow where power flows. uv.x = number of the piece (0..15).
uniform float on[16];
uniform vec3 colour[16];
uniform float clock = 0.0;
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l2 = vec3(0.0);
uniform vec3 lamp_l = vec3(0.0);
varying flat int who;
varying vec3 at;
void vertex() { who = clamp(int(UV.x * 16.0), 0, 15); at = VERTEX; }
void fragment() {
	float v = clamp(on[who], 0.0, 1.0); vec3 c = colour[who]; vec3 q = max(COLOR.rgb, vec3(0.0)); vec3 b = vec3(2.0 * q.r * sqrt(q.r), 5.0 * q.g * q.g, 3.0 * q.b * q.b);
	ALBEDO = mix(vec3(0.05, 0.052, 0.055), c * 0.35, v); ROUGHNESS = 0.35; SPECULAR = 0.5;
	IRRADIANCE = vec4(b.r * sky_l + b.g * room_l2 + b.b * lamp_l, 1.0); AO = 0.6; AO_LIGHT_AFFECT = 0.0;
	EMISSION = c * v * (0.95 + 0.25 * sin((at.x + at.y) * 90.0 - clock * 7.0));
}
