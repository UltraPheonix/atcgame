shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Sheets of rain further out: nested cylinders with streaks that shorten and slow with distance, the largest one carries drifting shafts.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable; uniform float t = 0.0; uniform float rate = 0.5; uniform float slow = 0.0; uniform vec3 light = vec3(0.6); uniform vec2 wind = vec2(0.0);
varying float v_y; varying flat vec2 v_d;
void vertex() { v_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; v_d = UV2; }
void fragment() {
	float R = v_d.x, h = v_d.y; float sp = mix(9.0, 1.6, slow); float az = UV.x; float a;
	float gust = texture(noise, vec2(az * 3.0 + t * 0.004, t * 0.013 + R)).g;
	if (R > 2000.0) { float lean = (UV.y - 0.5) * 0.035 * sign(wind.x + wind.y + 0.01); float x = az + lean; float shaft = texture(noise, vec2(x * 2.0 - t * 0.0011, 0.31 + UV.y * 0.05)).g * 0.6 + texture(noise, vec2(x * 5.0 - t * 0.0016, 0.72 + UV.y * 0.09)).g * 0.4; a = smoothstep(0.38, 0.92, shaft) * 0.34; }
	else {
		float sc = R / 34.0; float n1 = texture(noise, vec2(az * 9.0 * sqrt(sc), (UV.y * h + t * sp) / (22.0 * sqrt(sc)) )).r; float n2 = texture(noise, vec2(az * 23.0 * sqrt(sc) + 0.37, (UV.y * h + t * sp * 1.13) / (13.0 * sqrt(sc)))).r;
		a = smoothstep(0.50, 0.95, n1 * 0.55 + n2 * 0.55) * mix(0.20, 0.13, clamp(sc * 0.1, 0.0, 1.0)) * (0.5 + gust);
	}
	a *= rate * smoothstep(0.0, 0.12, UV.y) * smoothstep(1.0, 0.72, UV.y) * smoothstep(-8.0, 8.0, v_y) ; ALBEDO = light * mix(1.0, 0.86, step(2000.0, R)); ALPHA = clamp(a, 0.0, 0.6);
}
