shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
// Soft glow around a small lamp; always faces the camera and never shrinks below a couple of pixels.
uniform vec4 color : source_color = vec4(1.0);
uniform float power = 1.0;
void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = max(1.0, -c.z * 0.0035);
	POSITION = PROJECTION_MATRIX * vec4(c + VERTEX * s + vec3(0.0, 0.0, 0.2), 1.0);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = color.rgb * power * (1.6 * exp(-d * d * 60.0) + 0.35 * exp(-d * 5.0) * (1.0 - smoothstep(0.7, 1.0, d)));
}
