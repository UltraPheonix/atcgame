shader_type canvas_item;
// The replay is a record, not the world itself: a little less colour, darker towards the edges.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform float grey : hint_range(0.0, 1.0) = 0.3;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(l) * vec3(0.96, 1.0, 1.05), grey);
	vec2 p = SCREEN_UV - 0.5;
	c *= 1.0 - 0.75 * smoothstep(0.18, 0.62, dot(p, p));
	COLOR = vec4(c, 1.0);
}
