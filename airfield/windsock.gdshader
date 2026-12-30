shader_type spatial;
// A fabric cone that swings with g_wind: hangs limp in calm air, stands straight out from 15 knots, lit from inside its frame at night.
render_mode cull_disabled, diffuse_burley;
global uniform float g_night;
global uniform float g_wetness;
global uniform vec2 g_wind;
varying float along;

// UV.x 0 mouth .. 1 tail, VERTEX.yz the ring around the axis (unit radius)
void vertex() {
	float id = MODEL_MATRIX[3].x * 0.013 + MODEL_MATRIX[3].z * 0.021;
	float sp = length(g_wind);
	vec2 dir = sp > 0.05 ? g_wind / sp : vec2(1.0, 0.0);
	float sway = (sin(TIME * 0.9 + id) + 0.6 * sin(TIME * 2.3 + id * 3.0)) * 0.11;
	dir = mat2(vec2(cos(sway), sin(sway)), vec2(-sin(sway), cos(sway))) * dir;
	float fill = smoothstep(0.3, 7.7, sp);
	vec3 h = vec3(dir.x, 0.0, dir.y), side = vec3(-dir.y, 0.0, dir.x), p = vec3(0.0), t = h;
	const float L = 5.4;
	float n = UV.x * 8.0;
	for (int i = 0; i < 8; i++) { // the tail hangs lower than the mouth
		float f = float(i) / 7.0;
		float a = mix(0.35 + 1.15 * min(f * 2.2, 1.0), 0.02 + 0.10 * f, fill) + sin(TIME * (3.0 + sp * 0.5) - f * 5.0 + id) * 0.09 * f * fill;
		t = h * cos(a) - vec3(0.0, sin(a), 0.0);
		p += t * clamp(n - float(i), 0.0, 1.0) * L / 8.0;
	}
	vec3 up = normalize(cross(side, t));
	float r = mix(0.52, 0.26, UV.x) * mix(1.0, mix(0.35, 1.0, fill), UV.x);
	vec3 o = side * VERTEX.z + up * VERTEX.y;
	VERTEX = p + o * r + h * 0.12;
	NORMAL = normalize(o);
	along = UV.x;
}

void fragment() {
	float w = fwidth(along * 5.0) + 1e-4, s = along * 5.0;
	float band = smoothstep(-w, w, abs(fract(s * 0.5) - 0.5) - 0.25); // orange, white, orange, white, orange
	vec3 c = mix(vec3(0.62, 0.62, 0.59), vec3(0.62, 0.115, 0.018), band);
	ALBEDO = c * (1.0 - 0.25 * g_wetness); ROUGHNESS = 0.85;
	BACKLIGHT = c * 0.16;
	EMISSION = c * g_night * 0.10 * (1.0 - 0.7 * along);   // the lamp stands in the mouth
}
