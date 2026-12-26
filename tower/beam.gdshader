shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Light shaft: a cone whose brightness falls off along its length (UV.y = 1 at the lamp) and towards its silhouette.
uniform vec4 color : source_color = vec4(1.0);
uniform float power = 1.0;
void fragment() {
	float n = abs(dot(normalize(NORMAL), VIEW));
	float len = 1.0 - clamp(UV.y * 2.0, 0.0, 1.0); // cylinder side occupies the upper half of the texture
	ALBEDO = color.rgb * power * pow(n, 2.5) * (0.10 * exp(-len * 3.0) * (1.0 - len) + 0.35 * exp(-len * 40.0));
}
