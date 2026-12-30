shader_type canvas_item;
render_mode unshaded;
// The average colour of a whole picture in one dot, as a square root so that dark pictures keep their steps. A page of black glass still gives a little light.
varying vec4 share;
void vertex() { share = COLOR; }
void fragment() {
	vec3 s = vec3(0.0);
	for (int y = 0; y < 7; y++) for (int x = 0; x < 10; x++) s += pow(textureLod(TEXTURE, (vec2(float(x), float(y)) + 0.5) / vec2(10.0, 7.0), 0.0).rgb, vec3(2.2));
	s /= 70.0; float l = dot(s, vec3(0.2126, 0.7152, 0.0722));
	s = (s + vec3(0.004, 0.0065, 0.009)) * (0.55 / (0.22 + 6.0 * l));       // a bright page is not ten times as bright to the eye as a dark one
	COLOR = vec4(sqrt(clamp(s, 0.0, 1.0)), share.a);
}
