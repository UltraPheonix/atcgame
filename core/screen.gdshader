shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform float brightness = 1.0;
uniform float hover = 0.0;
void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float edge = smoothstep(0.0, 0.004, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = (c * edge + vec3(0.010, 0.012, 0.015)) * brightness + vec3(0.10, 0.13, 0.17) * fres * 0.35 + vec3(0.02, 0.05, 0.07) * hover * (1.0 - edge);
}
