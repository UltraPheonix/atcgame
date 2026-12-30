shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, specular_schlick_ggx;
// Window glass: only the reflection is added, the view behind is dimmed slightly. Rain runs down the outside.
uniform vec3 tint = vec3(0.93, 0.965, 0.95);
uniform float dim = 0.05;
uniform float rain = 0.0;           // 0..1
uniform float reflect_gain = 1.0;
uniform vec3 lamp = vec3(0.0);      // light caught by the drops at night
uniform float glint = 0.0;            // sun sparkle, only for the outside faces (inside it would sit in the middle of the view)
global uniform float g_night;
uniform sampler2D use_map : filter_linear_mipmap, repeat_enable, hint_default_transparent;   // the marks of tools/make_tower_surf.py: g smears, a specks
uniform vec2 pane = vec2(0.0);      // lower and upper edge of the windows, in the height of the model
varying vec3 at;
varying float smear;                  // what cleaning has left: thin in the middle, more towards the frame. Only seen against the light
void vertex() { at = VERTEX; }
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
// returns normal offset xy and coverage
vec3 drops(vec2 uv, float t, float amount) {
	vec3 o = vec3(0.0);
	for (int k = 0; k < 2; k++) {        // resting drops
		vec2 p = uv * (k == 0 ? 26.0 : 47.0) + float(k) * 7.3; vec2 id = floor(p); vec2 f = fract(p) - 0.5;
		float n = h21(id); vec2 c = (vec2(h21(id + 3.1), h21(id + 7.7)) - 0.5) * 0.6; float life = fract(n * 9.0 + t * 0.05);
		float r = 0.32 * n * smoothstep(0.0, 0.12, life) * smoothstep(1.0, 0.7, life) * step(1.0 - amount * 0.75, n);
		vec2 d = f - c; float m = smoothstep(r, r * 0.55, length(d) + 0.0001); o += vec3(d / max(r, 0.02) * m, m);
	}
	vec2 p = vec2(uv.x * 9.0, uv.y * 0.9); float col = floor(p.x); float n = h21(vec2(col, 1.7));   // runners
	float y = fract(p.y + t * (0.10 + 0.22 * n) + n * 11.0); vec2 q = vec2(fract(p.x) - 0.5 + 0.16 * sin(uv.y * 21.0 + n * 40.0), 0.0);
	float w = 0.05 + 0.05 * n; float head = smoothstep(0.03, 0.0, abs(y - 0.06)) * smoothstep(w * 1.7, w, abs(q.x)); float tail = smoothstep(0.06, 0.12, y) * smoothstep(0.75, 0.15, y) * smoothstep(w, w * 0.4, abs(q.x)) * 0.45;
	float on = step(1.0 - amount * 0.8, n); o += vec3(q.x / w, 0.4, 1.0) * max(head, tail) * on;
	return o;
}
void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fr = 0.04 + 0.96 * pow(1.0 - ndv, 5.0);
	vec3 d = rain > 0.01 ? drops(UV, TIME, rain) : vec3(0.0);
	d.z = clamp(d.z, 0.0, 1.0);
	NORMAL = normalize(NORMAL + (TANGENT * d.x - BINORMAL * d.y) * 0.55 * d.z);
	ALBEDO = vec3(0.0);
	METALLIC = 0.0;
	bool within = glint <= 0.0;
	SPECULAR = 0.5 * reflect_gain * (within ? mix(0.15, 1.35, smoothstep(0.35, 0.9, g_night)) : 1.0);   // from inside the pane mirrors the room: by day nobody sees that, at night two panes show the lamps and screens again, softly
	ROUGHNESS = within ? 0.10 : 0.03;
	vec4 w = texture(use_map, UV * 0.62 + at.zx * 0.043); vec4 w2 = texture(use_map, UV.yx * 1.9);
	vec2 q = abs(at.xz); float far = max(max(q.x, q.y), (q.x + q.y) * 0.70711); float side = (1.0 - abs(UV.x) / (far * 0.41421)) * 3.0;    // metres to the corner post
	bool pan = pane.y > pane.x; float low = pan ? max(at.y - pane.x, 0.0) : 9.0; float top = pan ? max(pane.y - at.y, 0.0) : 9.0;
	float rimmed = clamp(0.55 * exp(-max(side, 0.0) * 7.0) + 0.75 * exp(-low * 7.0) + 0.12 * exp(-top * 12.0), 0.0, 1.0);      // the upper edge is seen against the bright sky: hardly anything there
	smear = glint > 0.0 ? 0.0 : clamp((0.06 + 0.80 * rimmed) * (w.g * 0.8 + 0.25 * w2.g + 0.15 * w.r) + 0.5 * w2.a, 0.0, 1.0) * 0.45;      // marks stay where hands and buckets reach
	EMISSION = smear * vec3(0.016, 0.017, 0.018) * (1.0 - g_night) + d.z * (vec3(0.10, 0.115, 0.125) * (1.0 - g_night) * (0.5 + 0.8 * clamp(-d.y, 0.0, 1.0)) + lamp * 0.05);
	if (within) EMISSION += vec3(0.0016, 0.0042, 0.0038) * (1.0 + 2.0 * (1.0 - ndv)) * (1.0 - g_night);      // coated glass: a breath of green by day
	ALPHA = clamp(dim + fr * (within ? mix(0.5, 1.0, g_night) : 1.0) + d.z * 0.32, 0.0, 1.0);
}
void light() {
	float s = pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 1400.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * s * glint;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * smear * (0.030 * pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 10.0) + 0.0012);
}
