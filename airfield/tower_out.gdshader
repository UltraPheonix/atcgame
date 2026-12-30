shader_type spatial;
// The operations building at the foot of the tower and everything added to the outside of the tower itself (assets/tower_out, tools/make_tower_out.py).
// The same shader dresses the shaft and the drum. Places come from the world, so nothing needs a texture layout. kind: see KINDS in airfield/af_tower_out.gd
render_mode diffuse_burley;
#include "res://world/relief.gdshaderinc"
#include "res://world/murk.gdshaderinc"
#include "res://world/photo.gdshaderinc"
global uniform float g_night;
global uniform float g_wetness;
global uniform float snow_cover;
uniform int kind = 0;
uniform vec3 paint : source_color = vec3(0.8);
uniform float rough = 0.5;
uniform float metal = 0.0;
uniform vec3 glow : source_color = vec3(0.0);       // light it gives at night
uniform float by_day = 0.0;                          // share of that light in daytime
uniform sampler2D cast_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cast_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
const vec2 AXIS = vec2(0.0, 95.0);
varying vec3 wp; varying vec3 wn;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }

// An office behind a pane: ceiling with light panels, floor, back wall, desks. o = place on the pane from the lower left corner of the room, r = line of sight
vec3 office(vec2 o, vec3 r, vec2 room, float seed, float px) {
	float deep = 5.5; float ty = r.y > 0.0 ? (room.y - o.y) / r.y : -o.y / min(r.y, -0.001); float tx = r.x > 0.0 ? (room.x - o.x) / r.x : -o.x / min(r.x, -0.001); float tz = deep / max(r.z, 0.02); float t = min(min(ty, tx), tz); vec3 h = vec3(o, 0.0) + r * t; vec3 c;
	vec3 wall = mix(vec3(0.62, 0.58, 0.52), vec3(0.46, 0.52, 0.55), step(0.6, rl_hash(vec2(seed, 3.0))));
	if (t == ty) c = r.y > 0.0 ? vec3(0.66) + 2.2 * step(abs(fract(h.x / 1.8) - 0.5), 0.17) * step(abs(fract(h.z / 2.4) - 0.5), 0.36) : vec3(0.16, 0.15, 0.14);
	else if (t == tx) c = wall * 0.8;
	else { c = wall; float s = floor(h.x / 1.1); c = mix(c, vec3(0.25, 0.17, 0.11), step(h.y, 0.4 + 1.7 * rl_hash(vec2(s, seed + 7.0))) * step(0.45, rl_hash(vec2(s, seed)))); }
	float td = 1.3 / max(r.z, 0.02); if (td < t && px < 0.1) { vec2 d = o + r.xy * td; float s = floor(d.x / 1.7); vec2 f = vec2(fract(d.x / 1.7) * 1.7 - 0.85, d.y); if (f.y < 0.75 && f.y > 0.69 || abs(f.x) < 0.28 && f.y > 0.86 && f.y < 1.2 && rl_hash(vec2(s, seed + 1.0)) > 0.3) c = f.y > 0.8 ? vec3(0.03, 0.04, 0.05) : vec3(0.45, 0.33, 0.21); else if (f.y < 1.35 && abs(f.x - 0.35) < 0.22 && rl_hash(vec2(s, seed + 5.0)) > 0.66) c = vec3(0.07, 0.08, 0.11); }
	return c * exp(-t * 0.05);
}

void fragment() {
	vec3 n = normalize(wn); if (!FRONT_FACING) n = -n; vec3 dir = normalize(wp - CAMERA_POSITION_WORLD); float up = n.y;
	bool flat_ = abs(n.y) > 0.75; vec3 tu = flat_ ? vec3(1.0, 0.0, 0.0) : normalize(vec3(-n.z, 0.0, n.x)); vec3 tv = normalize(cross(n, tu)); if (tv.y < 0.0) tv = -tv; if (flat_) tv = vec3(0.0, 0.0, 1.0);
	vec3 p = wp - vec3(AXIS.x, 0.0, AXIS.y); vec2 q = flat_ ? p.xz : vec2(dot(p, tu), wp.y); vec2 gx = dFdx(q), gy = dFdy(q); vec2 pw = max(abs(gx) + abs(gy), vec2(1e-4)); float px = max(pw.x, pw.y); float face = floor(atan(n.x, -n.z) * 2.5465 + 0.5);
	vec3 col = paint; float r = rough, m = metal, sp = 0.5; vec3 em = glow * mix(by_day, 1.0, g_night); vec2 sl = vec2(0.0); float ao = 1.0; float wide = rl_noise(q * 0.11 + face * 3.0);
	if (kind == 1) { // hard-burnt brick, 240 x 71 mm with 12 mm of mortar, half a brick over
		vec2 b = q / vec2(0.25, 0.083); float row = floor(b.y); b.x += 0.5 * mod(row, 2.0); vec2 id = vec2(floor(b.x), row); vec2 f = fract(b); float fine = rl_fade(0.16, px); vec2 aa = pw / vec2(0.25, 0.083);
		float mort = 1.0 - smoothstep(0.024, 0.024 + aa.x + 0.02, min(f.x, 1.0 - f.x)) * smoothstep(0.075, 0.075 + aa.y + 0.04, min(f.y, 1.0 - f.y)); float h = rl_hash(id + face * 13.0);
		vec3 one = mix(paint * 0.62, paint * 1.35, h); one = mix(one, vec3(0.055, 0.050, 0.052), step(0.86, rl_hash(id + 91.0)) * 0.75); col = mix(paint, one, fine); col = mix(col, vec3(0.30, 0.285, 0.26), mix(0.20, mort, fine) * 0.8);
		float patch_ = rl_hash(floor(vec2(q.x / 3.0, q.y / 1.6)) + face); col *= 0.90 + 0.12 * patch_ * rl_fade(1.5, px) + 0.16 * wide; r = 0.86; sp = 0.3; sl += vec2(rl_joint(b.x, 1.0, 0.06, aa.x), -rl_joint(b.y, 1.0, 0.16, aa.y)) * 0.5 * fine;
		col *= 1.0 - 0.34 * rl_foot(q.y, q.x); float chalk = rl_streak(q.x, mod(22.0 - q.y, 4.2), 2.6, face + 2.0); col = mix(col, vec3(0.42, 0.40, 0.37), chalk * 0.16);
	} else if (kind == 2) { // concrete out of climbing shutters, 3 m lifts, tie holes, water marks
		vec3 ph = photo_tone(cast_a, q * 0.369 + face * 0.37, gx * 0.369, gy * 0.369); vec3 far_ = photo_tone(cast_a, q.yx * 0.061 + 0.3, gx.yx * 0.061, gy.yx * 0.061); vec2 lift = vec2(q.x / 1.25, (q.y + 0.7) / 3.0); float j = max(rl_line(q.y + 0.7, 3.0, 0.022, pw.y), 0.6 * rl_line(q.x + 0.62, 1.25, 0.012, pw.x));
		col = paint * mix(vec3(1.0), ph, 0.85) * mix(vec3(1.0), far_, 0.7) * (0.93 + 0.14 * rl_hash(floor(lift) + face * 7.0)); col *= 1.0 - 0.45 * j; vec2 t = abs(vec2(rl_near(q.x, 1.25), mod(q.y + 0.7, 3.0) - 1.5)) - vec2(0.36, 0.75); float hole = smoothstep(0.036, 0.028, length(t)) * rl_fade(0.07, px); col *= 1.0 - 0.75 * hole;
		float run = rl_streak(q.x, mod(-(q.y + 0.7), 3.0), 2.4, floor(lift.y) + face * 3.0); float long_ = rl_streak(q.x * 0.6, 60.0 - q.y, 52.0, face); col *= 1.0 - 0.26 * run - 0.24 * long_; col = mix(col, vec3(0.055, 0.060, 0.045), 0.22 * smoothstep(12.0, 0.0, q.y) * wide); col *= 1.0 - 0.3 * rl_foot(q.y, q.x);
		vec2 cn = textureGrad(cast_n, q * 0.369 + face * 0.37, gx * 0.369, gy * 0.369).rg * 2.0 - 1.0; sl += -cn * 0.5 * rl_fade(0.3, px) + vec2(0.4 * rl_joint(q.x + 0.62, 1.25, 0.02, pw.x), 0.7 * rl_joint(q.y + 0.7, 3.0, 0.03, pw.y)); r = 0.82; sp = 0.35;
	} else if (kind == 3) { // cassettes of coated aluminium, 1.24 x 1.05 m, open joints, screws at the edges
		vec2 pitch = vec2(1.244, 1.05); vec2 c = vec2(q.x + pitch.x * 0.5, q.y + 0.22) / pitch; vec2 id = floor(c) + face * vec2(17.0, 5.0); vec2 f = fract(c); float j = max(rl_line(q.x + pitch.x * 0.5, pitch.x, 0.016, pw.x), rl_line(q.y + 0.22, pitch.y, 0.020, pw.y));
		col = paint * (0.955 + 0.075 * rl_hash(id) * rl_fade(0.9, px) + 0.05 * wide); sl += rl_sheet(id, f, 0.017, max(pw.x / pitch.x, pw.y / pitch.y)) + vec2(rl_joint(q.x + pitch.x * 0.5, pitch.x, 0.022, pw.x), rl_joint(q.y + 0.22, pitch.y, 0.026, pw.y)) * 0.7;
		float below = (1.0 - f.y) * pitch.y; float run = rl_streak(q.x, below, 1.1, id.y) * 0.6 + rl_streak(q.x * 0.7, mod(-q.y, 6.3), 5.0, id.y * 0.0 + face) * 0.7; col = mix(col, vec3(0.115, 0.105, 0.090), 0.24 * clamp(run, 0.0, 1.0)); col *= 1.0 - 0.80 * j;
		vec2 s = min(f, 1.0 - f) * pitch - vec2(0.035); float sc = smoothstep(0.009, 0.005, length(vec2(s.x, mod(s.y, 0.3)))) * rl_fade(0.02, px); col *= 1.0 - 0.5 * sc; r = rough + 0.10 * (rl_hash(id + 3.0) - 0.5) + 0.14 * run;
	} else if (kind == 4) { // window: 90 mm behind the wall is the glass, behind it a room, some with blinds
		vec2 cell = vec2(1.5, 4.2); vec2 g = vec2(q.x / cell.x, (q.y - 5.2) / cell.y); vec2 id = floor(g); vec3 rr = vec3(dot(dir, tu), dir.y, max(-dot(dir, n), 0.02)); float room = floor(id.x / 3.0); float seed = room + id.y * 31.0 + face * 57.0; float lit = step(0.42, rl_hash(vec2(seed, 1.0)));
		vec3 in_ = px < 0.8 ? office(vec2(q.x - room * 4.5, fract(g.y) * cell.y - 0.4), rr, vec2(4.5, 3.2), seed, px) : vec3(0.5); float b = rl_hash(vec2(id.x + id.y * 7.0, face + 9.0)); float blind = b > 0.62 ? (b - 0.62) * 5.0 : 0.0; float vb = fract(g.y); float sh = step(1.0 - 0.18 - blind * 0.42, vb) * step(0.02, blind);
		vec3 slat = vec3(0.62, 0.60, 0.55) * (0.75 + 0.25 * smoothstep(0.0, 0.5, fract(q.y / 0.05)) * rl_fade(0.05, px)); col = mix(in_ * 0.075, slat * 0.5, sh); em = mix(in_ * vec3(1.0, 0.80, 0.55), slat * vec3(0.55, 0.38, 0.22), sh) * lit * g_night * 1.15 + in_ * 0.020;
		sl += rl_sheet(id + face, vec2(fract(g.x), 0.5), 0.010, pw.x / cell.x); r = 0.045; sp = 0.95; m = 0.25 * (1.0 - sh); float smear = rl_streak(q.x, (1.0 - vb) * cell.y - 0.8, 1.6, id.y); r += 0.10 * smear; col += 0.012 * smear;
	} else if (kind == 5) { // round gravel over a roof
		vec3 g1 = photo_tone(stones_a, q * 0.55, gx * 0.55, gy * 0.55); col = paint * mix(vec3(1.0), g1, 0.9) * (0.86 + 0.3 * wide); col = mix(col, vec3(0.045, 0.055, 0.030), smoothstep(0.62, 0.85, rl_noise(q * 0.45 + 9.0)) * 0.5); r = 0.95; sp = 0.2;
	} else if (kind == 6) { // light: letters, tubes, strips
		r = 0.35;
	} else if (kind == 7) { // louvres
		float l = 0.14; float f = fract(q.y / l); float fine = rl_fade(l, pw.y); col = paint * mix(0.62, mix(1.12, 0.22, smoothstep(0.45, 1.0, f)), fine); sl.y += 0.7 * fine * (1.0 - smoothstep(0.55, 0.6, f)); r = 0.5;
	} else if (kind == 8) { // anodised fins and frames
		col = paint * (0.92 + 0.14 * rl_hash(floor(vec2(q.x / 1.5, q.y / 4.2)) + face)); float grime = rl_streak(q.x + wp.z, mod(5.2 - q.y, 4.2), 1.6, 4.0); col *= 1.0 - 0.18 * grime; r = rough + 0.12 * wide;
	} else if (kind == 9) { // the entrance hall behind glass: stone floor, warm wooden wall, a long desk, lights
		vec3 rr = vec3(dot(dir, tu), dir.y, max(-dot(dir, n), 0.02)); vec2 o = vec2(q.x, q.y); float H = 4.5, D = 7.0; float ty = rr.y > 0.0 ? (H - o.y) / rr.y : -o.y / min(rr.y, -0.001); float tz = D / rr.z; float t = min(ty, tz); vec3 h = vec3(o, 0.0) + rr * t; vec3 c;
		if (ty < tz) c = rr.y > 0.0 ? vec3(0.60, 0.44, 0.28) * (0.8 + 0.3 * step(0.5, fract(h.x / 0.12))) + 3.0 * smoothstep(0.10, 0.07, length(fract(h.xz / vec2(1.8, 2.0)) - 0.5) * 1.8) : vec3(0.32, 0.31, 0.29) * (0.92 + 0.12 * rl_hash(floor(h.xz / 0.6)));
		else { c = vec3(0.36, 0.23, 0.13) * (0.80 + 0.32 * rl_hash(vec2(floor(h.x / 0.14), 2.0))); if (abs(h.x) > 7.0) c = vec3(0.55, 0.53, 0.49); if (abs(abs(h.x) - 9.5) < 0.9 && h.y < 2.5) c = vec3(0.30, 0.31, 0.32) * (0.8 + 0.5 * step(0.03, abs(abs(h.x) - 9.5))); if (abs(h.x) < 2.6 && abs(h.y - 3.2) < 0.28) c = vec3(1.7, 1.5, 1.2); }
		float td = 4.6 / rr.z; if (td < t) { vec2 d = o + rr.xy * td; if (abs(d.x) < 2.9 && d.y < 1.12) c = d.y > 1.05 ? vec3(0.75, 0.73, 0.69) : vec3(0.20, 0.13, 0.08) * (0.8 + 0.4 * step(0.5, fract(d.x / 0.3))); if (length(vec2(d.x - 0.7, d.y - 1.42)) < 0.13 || abs(d.x - 0.7) < 0.24 && d.y > 1.1 && d.y < 1.3) c = vec3(0.10, 0.11, 0.16); }
		col = c * 0.10; em = c * vec3(1.0, 0.80, 0.56) * (0.045 + 0.95 * g_night); r = 0.04; sp = 0.9; m = 0.12; sl += rl_sheet(floor(q / vec2(1.5, 2.6)), fract(q / vec2(1.5, 2.6)), 0.008, pw.x / 1.5);
	} else { // painted or galvanised steel
		col = paint * (0.92 + 0.16 * wide); r = rough + 0.12 * (wide - 0.5); if (!flat_ && kind == 0) col *= 1.0 - 0.14 * rl_streak(q.x, mod(-q.y, 3.0), 2.4, face);
	}
	if (sl != vec2(0.0)) NORMAL = normalize((VIEW_MATRIX * vec4(rl_bend(n, tu, tv, sl), 0.0)).xyz); else NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float wet = g_wetness * clamp(up * 0.8 + 0.3, 0.0, 1.0); if (kind != 4 && kind != 9) col *= mix(1.0, 0.64, wet * (1.0 - m)); r = mix(r, min(r, 0.2), wet * 0.75);
	float sn = smoothstep(0.05, 0.4, snow_cover * 1.3 - rl_noise(wp.xz * 0.7) * 0.4 * (1.0 - snow_cover)) * smoothstep(0.5, 0.85, up) * (kind == 6 ? 0.0 : 1.0); col = mix(col, vec3(0.80, 0.84, 0.90), sn); r = mix(r, 0.92, sn); m *= 1.0 - sn;
	ALBEDO = col; ROUGHNESS = clamp(r, 0.03, 1.0); METALLIC = m; SPECULAR = sp; EMISSION = em * (1.0 - 0.8 * sn) + murk(wp, CAMERA_POSITION_WORLD); AO = ao;
}
