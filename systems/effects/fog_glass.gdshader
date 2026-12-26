shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
// Condensation on the inside of a cab window. Fine droplets scatter the view, so lamps become soft balls of light; the middle clears first and
// the edges last, water collects at the bottom and runs in thin clear lines. UV 0..1 across the pane, UV.y = 0 at the top. Nothing is drawn at fog 0.
uniform float fog : hint_range(0.0, 1.0) = 0.0;
uniform float heat = 0.0;            // 1 = the heating wires are warm: clear bands spread from them
uniform vec2 size_m = vec2(6.4, 3.2);
uniform float seed = 0.0;
uniform float drip = 0.0;            // how long it has been wet, in s: the runs grow downwards
uniform vec3 veil = vec3(0.5);       // light caught by the droplets
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

float h1(float n) { return fract(sin(n * 127.1 + seed * 3.7) * 43758.5453); }
float h2(vec2 p) { p = fract(p * vec2(123.34, 456.21) + seed * 0.37); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
float cloud(vec2 p) { return vn(p) * 0.5 + vn(p * 2.1 + 3.7) * 0.28 + vn(p * 4.7 + 9.1) * 0.15 + vn(p * 11.0) * 0.07; }

void fragment() {
	if (fog < 0.004) discard;
	vec2 p = UV * size_m; vec2 e = min(UV, 1.0 - UV) * size_m;             // metres from the nearest edge
	float edge = exp(-min(e.x, min(e.y * 0.8, (1.0 - UV.y) * size_m.y * 0.55)) * 1.7);
	float n = cloud(p * vec2(1.3, 1.0) + seed);
	float a = clamp(fog * 1.75 - (1.0 - edge) * 0.75 + (n - 0.5) * 0.9 * (1.0 - fog * 0.7), 0.0, 1.0); a = smoothstep(0.02, 0.85, a);
	// fine wires every four centimetres: a warm band clears round each of them
	float wire = abs(fract(p.y / 0.04) - 0.5) * 2.0; a *= mix(1.0, smoothstep(heat * 1.15 - 0.3, heat * 1.15 + 0.1, wire + (n - 0.5) * 0.5), step(0.01, heat));
	// runs: thin clear tracks with a bead at the lower end
	float bead = 0.0;
	for (int k = 0; k < 2; k++) {
		float w = k == 0 ? 0.23 : 0.11; float id = floor(p.x / w) + float(k) * 57.0; float r = h1(id); float on = step(0.45, r) * step(0.35, fog);
		float x = (0.5 + (h1(id + 7.0) - 0.5) * 0.6) * w + sin(p.y * 9.0 + r * 30.0) * 0.006 + sin(p.y * 31.0 + r * 9.0) * 0.0018;
		float top = h1(id + 13.0) * 0.55 * size_m.y; float len = max(0.0, drip - h1(id + 21.0) * 260.0) * (0.004 + 0.010 * h1(id + 5.0)); float yy = p.y - top;
		float dx = abs(mod(p.x, w) - x); float half_w = 0.0030 + 0.0022 * r; float in_run = on * step(0.0, yy) * step(yy, len);
		a *= 1.0 - in_run * smoothstep(half_w, half_w * 0.45, dx) * 0.92;
		bead = max(bead, on * step(0.02, len) * smoothstep(half_w * 1.8, half_w * 0.5, length(vec2(dx, (yy - len) * 0.55))));
	}
	float grain = h2(floor(p * 900.0)) - 0.5; float near = 1.0 - smoothstep(0.0006, 0.004, length(fwidth(p)));
	a = clamp(a + grain * 0.10 * near * a, 0.0, 1.0);
	float lod = mix(1.5, 5.2, sqrt(a)); vec2 px = 1.0 / vec2(textureSize(screen_tex, 0)); vec2 o = px * exp2(lod) * 0.75;
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.36;
	c += (textureLod(screen_tex, SCREEN_UV + vec2(o.x, o.y * 0.4), lod).rgb + textureLod(screen_tex, SCREEN_UV + vec2(-o.x, -o.y * 0.4), lod).rgb + textureLod(screen_tex, SCREEN_UV + vec2(-o.x * 0.4, o.y), lod).rgb + textureLod(screen_tex, SCREEN_UV + vec2(o.x * 0.4, -o.y), lod).rgb) * 0.16;
	vec3 wet = textureLod(screen_tex, SCREEN_UV + vec2(0.0, 0.02), 1.0).rgb;
	c = mix(c * 0.90, veil, 0.34 * a); c = mix(c, wet * 1.1, bead);
	ALBEDO = c; ALPHA = max(a * 0.93, bead * 0.8);
}
