shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx, shadows_disabled;
// RAIN ON GLASS, made for the cab windows (tower/).
//
// How to use: a quad (or any mesh) just outside the pane, 1-2 cm off the glass, with UV running 0..1 across it, UV.y = 0 at the TOP.
//   var m := ShaderMaterial.new(); m.shader = load("res://world/rain_glass.gdshader")
//   m.set_shader_parameter("size_m", Vector2(width, height))     # pane size, keeps drops the same size on every window
//   every frame or few: m.set_shader_parameter("rain", Sim.wx.precip_rate if Sim.wx.precip == "rain" else 0.0)
//   optional: "wetness" lets drops linger after the rain stops (feed a value that decays), "slant" = sideways drift from wind (m per m of fall),
//   "seed" per pane so that neighbours differ, "refraction" = 0 for the cheap version without the screen texture lookup being visible.
// Independent of g_wetness. With rain = 0 and wetness = 0 every pixel is discarded: a dry window costs next to nothing and shows nothing.
// Needs one screen copy (shared with every other screen-reading material). Set render_priority higher than the glass itself.
uniform float rain : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec2 size_m = vec2(2.0, 2.4);
uniform float slant = 0.0;
uniform float seed = 0.0;
uniform float refraction : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

vec3 h3(vec2 p) { vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); a += dot(a, a.yxz + 33.33); return fract((a.xxy + a.yzz) * a.zyx); }

// Beads that sit, grow and fade. xy = slope, z = mask
vec3 beads(vec2 p, float cell, float amt, float tm) {
	vec2 g = p / cell; vec2 id = floor(g); vec2 f = fract(g) - 0.5; vec3 r = h3(id + seed * 17.0); float life = fract(tm * 0.03 * (0.5 + r.z) + r.x); float on = step(r.z, amt); float R = (0.12 + 0.26 * r.y) * smoothstep(0.0, 0.25, life) * smoothstep(1.0, 0.8, life);
	vec2 d = f - (r.xy - 0.5) * 0.5; d.y *= 0.88; d += (vec2(sin(d.y * 19.0 + r.x * 9.0), cos(d.x * 17.0))) * 0.018; float l = length(d); float m = smoothstep(R, R * 0.62, l) * on; return vec3(d / max(R, 1e-3) * m, m);
}
// Runners: heavy drops that slide in fits and starts and leave a broken trail
vec3 runners(vec2 p, float w, float amt, float tm) {
	p.x -= p.y * slant; vec2 cell = vec2(w, w * 7.0); vec2 id = floor(vec2(p.x / cell.x, 0.0)); vec3 rc = h3(id + seed * 31.0 + 5.0); float y = p.y / cell.y - tm * (0.05 + 0.10 * rc.x) + rc.y * 9.0; float iy = floor(y); vec3 r = h3(vec2(id.x, iy) + seed * 7.0 + 2.0); float fy = fract(y); float fx = fract(p.x / cell.x) - 0.5;
	float on = step(r.z, amt); float st = fract(tm * (0.10 + 0.08 * r.y) + r.x); float yd = 0.86 - 0.66 * (1.0 - smoothstep(0.0, 0.75, st)) ; yd = mix(0.2, 0.88, smoothstep(0.1, 0.9, st)); float wob = sin(fy * 23.0 + r.x * 40.0) * 0.07 + sin(fy * 9.0 + r.y * 20.0) * 0.10; float xo = (r.x - 0.5) * 0.45 + wob;
	vec2 d = vec2((fx - xo) * cell.x, (fy - yd) * cell.y); float R = w * (0.13 + 0.07 * r.y); d.y *= 0.72; float l = length(d); float head = smoothstep(R, R * 0.55, l) * on; vec2 n = d / R * head;
	float tr = step(fy, yd) * smoothstep(yd - 0.75, yd - 0.05, fy) * on; float tw = R * 0.62 * (0.45 + 0.55 * smoothstep(yd - 0.7, yd, fy)); float dx = (fx - xo) * cell.x; float bk = smoothstep(0.25, 0.6, h3(vec2(floor(p.y / (w * 0.16)), id.x)).x + 0.25 * smoothstep(yd - 0.35, yd, fy)); float trail = smoothstep(tw, tw * 0.4, abs(dx)) * tr * bk; n.x += dx / tw * trail * 0.8; return vec3(n, max(head, trail * 0.75));
}
void fragment() {
	float wet = max(rain, wetness); if (wet < 0.004) discard;
	vec2 p = UV * size_m; float tm = TIME; float a = clamp(wet * 1.3, 0.0, 1.0);
	vec3 s = beads(p, 0.026, 0.55 * a, tm); s += beads(p + 3.1, 0.011, 0.50 * a, tm * 1.3) * vec3(0.7); s += beads(p + 7.7, 0.048, 0.22 * a, tm * 0.6); vec3 r1 = runners(p, 0.085, 0.55 * rain, tm); vec3 r2 = runners(p + 1.37, 0.052, 0.40 * rain, tm * 1.25);
	s.xy *= 1.0 - max(r1.z, r2.z) * 0.8; s += r1 + r2; float m = clamp(s.z, 0.0, 1.0); vec2 n = clamp(s.xy, vec2(-1.4), vec2(1.4));
	float px = length(fwidth(p)); float far = smoothstep(0.004, 0.02, px); // too far to see single drops: a faint blur
	float film = 0.10 * rain; vec2 uv = SCREEN_UV - n * vec2(0.030, -0.040) * refraction * (1.0 - far) * m; vec3 bg = textureLod(screen_tex, clamp(uv, vec2(0.002), vec2(0.998)), mix(1.2, 2.2, m) * refraction).rgb;
	float rim = smoothstep(0.55, 1.1, length(n)) * m; float glint = pow(clamp(-n.y * 0.7 - n.x * 0.35, 0.0, 1.0), 4.0) * m; vec3 c = bg * (1.0 - 0.38 * rim) + bg * glint * 0.55;
	ALBEDO = vec3(0.0); EMISSION = c; ROUGHNESS = 1.0; SPECULAR = 0.0; ALPHA = clamp(max(m * 0.92, film), 0.0, 1.0) * smoothstep(0.004, 0.05, wet) * (1.0 - far * 0.6);
}
