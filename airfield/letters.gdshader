shader_type spatial;
// Lettering on signs and buildings, lit from inside at night.
render_mode blend_mix, depth_draw_never;
global uniform float g_night;
uniform float power = 1.0; uniform float fog_day = 0.0;      // signs of the airfield: the electricity of their lamps; 1 = lit by day too, in fog
uniform sampler2D glyphs : filter_linear_mipmap_anisotropic, repeat_disable;
void fragment() {
	float sd = texture(glyphs, UV).r; float w = clamp(fwidth(sd) * 0.75, 0.01, 0.5);
	float a = smoothstep(0.502 - w, 0.502 + w, sd);
	if (a < 0.004) discard;
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c * 0.8; ALPHA = a; ROUGHNESS = 0.5; EMISSION = c * COLOR.a * mix(0.03, 1.05, max(g_night, fog_day)) * power;
}
