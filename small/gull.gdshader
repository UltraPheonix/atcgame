shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// A gull: colours at the corners, and for the ones in the air the beat of the wings.
uniform float beat = 0.0;
void vertex() {
	float i = float(INSTANCE_ID);
	float w = sin(TIME * (11.0 + 3.0 * fract(i * 0.5698)) + i * 1.7);
	float far = abs(VERTEX.x);
	VERTEX.y += beat * (w * far * 0.62 + (w - 0.3) * max(0.0, far - 0.33) * 0.35 - w * 0.03);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
