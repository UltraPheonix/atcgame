shader_type spatial;
// One shader for every aircraft surface. COLOR.r carries the material id (see tools/make_aircraft.py), UV/UV2 the rest position:
// UV = (metres aft of the nose, height above ground), UV2 = (metres right of the centreline, distance along the skin or chord fraction).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float g_night;
global uniform float g_wetness;
#include "res://world/murk.gdshaderinc"

uniform vec4 dims = vec4(37.6, 3.85, 2.07, 1.975); // length, centreline height, half height, half width
uniform vec4 ck_rect = vec4(0.0, 1.0, 0.0, 1.0);
uniform sampler2D ck_tex : filter_linear, repeat_disable;
uniform int n_win = 0;
uniform vec4 win_rows[4]; // first, last, height rel. centre, pitch
uniform vec2 win_size = vec2(0.235, 0.34);
uniform int n_doors = 0;
uniform vec4 doors[12];   // x, sill rel. centre, width, height
uniform float door_kind[12]; // 0 both sides, 2 left only, 3 overwing exit, 4 right only (cargo), 5 left main deck cargo door
uniform vec4 fair = vec4(0.0);

uniform vec3 c_base : source_color = vec3(0.9);
uniform vec3 c_a : source_color = vec3(0.1, 0.2, 0.4);
uniform vec3 c_b : source_color = vec3(0.8, 0.6, 0.3);
uniform vec3 c_tail : source_color = vec3(0.1, 0.2, 0.4);
uniform vec3 c_belly : source_color = vec3(0.62, 0.64, 0.66);
uniform vec3 c_eng : source_color = vec3(0.9);
uniform vec3 c_title : source_color = vec3(0.1, 0.2, 0.4);
uniform vec3 c_em1 : source_color = vec3(1.0);
uniform vec3 c_em2 : source_color = vec3(1.0);
uniform float belly_h = -0.62;     // below this (in half heights) the belly colour starts
uniform vec4 sweep = vec4(-9.0, -9.0, 0.6, 0.9);  // boundary height at front and back, start, end (fractions of the length)
uniform vec4 sweep2 = vec4(1.6, 0.0, 0.0, 0.0);   // power, modulation (1 wave, 2 ridge), amplitude, pinstripe width m
uniform vec4 diag = vec4(9.0, 0.6, 0.0, 0.0);     // start fraction, lean (m per m of height), stripe width m, stripe count
uniform vec4 cheat = vec4(9.0, 9.0, 9.0, 9.0);    // two bands: from, to (half heights)
uniform float tail_mode = 0.0;     // 0 solid 1 gradient 2 sun rings 3 chevrons 4 stripes 5 white with coloured trailing part
uniform float nose_x = 0.0;        // metres of nose painted in c_a (0 = none)
uniform vec4 fin = vec4(5.2, 29.0, 11.6, 36.0);   // root height, root LE, tip height, tip TE

uniform sampler2D title_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 title_rect = vec4(0.0, 0.0, 0.0, 1.0); // start x, centre height along the skin, width, height
uniform sampler2D reg_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 reg_rect = vec4(0.0, 0.0, 0.0, 1.0);
uniform sampler2D emblem_tex : filter_linear_mipmap, repeat_disable;
uniform vec4 emblem_rect = vec4(0.0, 0.0, 0.0, 1.0); // centre x, centre height, size, 1 = reads the same way on both sides (letters)

uniform float seed = 0.0;
uniform float dirt = 0.5;
uniform float cabin = 0.0;       // cabin lighting 0..1
uniform float logo = 0.0;        // tail logo lights 0..1
uniform vec4 lens = vec4(0.0);   // red, green, white, beacon
uniform float fade = 1.0;        // 0 = lost in cloud
uniform float glow = 0.0;        // warm light from fire
uniform float soot = 0.0;
uniform float blades = 1.0;      // 0 hides propeller blades once the blur disc takes over

varying flat int mid;
varying flat int ex;
varying vec3 rp;
varying float arc;

float h11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float h21(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
float cov(float d, float px) { return clamp(0.5 - d / max(px, 1e-5), 0.0, 1.0); }          // 1 inside (d < 0), filtered over a pixel
float line(float d, float w, float px) { return clamp((w * 0.5 + px * 0.5 - abs(d)) / px, 0.0, 1.0) * min(1.0, w / px); }
float rbox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float ridge(float x) { float a = 0.0, k = 1.0, f = 0.085; for (int i = 0; i < 4; i++) { a += k * abs(fract(x * f + 0.37 * float(i)) * 2.0 - 1.0); k *= 0.42; f *= 2.3; } return a; }

// The parts that move: two vectors each, a turn and a shift with the size (0 = not shown). COLOR.a holds the number of the part.
uniform bool rigged = false;
uniform vec4 pose[96];

void vertex() {
	if (rigged) {
		int part = int(COLOR.a * 255.0 + 0.5);
		if (part > 0 && part < 48) { vec4 turn = pose[part * 2], at = pose[part * 2 + 1]; VERTEX = (VERTEX + 2.0 * cross(turn.xyz, cross(turn.xyz, VERTEX) + turn.w * VERTEX)) * at.w + at.xyz; NORMAL += 2.0 * cross(turn.xyz, cross(turn.xyz, NORMAL) + turn.w * NORMAL); }
	}
	mid = int(COLOR.r * 255.0 + 0.5); ex = int(COLOR.b * 255.0 + 0.5);
	rp = vec3(UV2.x, UV.y, UV.x); arc = UV2.y;
}

// Paint scheme shared by fuselage, fin, winglets and nacelles. h = height in half heights above the centreline.
vec3 scheme(vec3 p, float px, bool on_tail) {
	float L = dims.x, h = (p.y - dims.y) / dims.z, f = p.z / L; float ph = px / dims.z;
	vec3 c = c_base;
	c = mix(c, c_belly, cov(h - belly_h, ph));
	if (sweep.y > -5.0) {
		float t = clamp((f - sweep.z) / (sweep.w - sweep.z), 0.0, 1.0);
		float b = mix(sweep.x, sweep.y, pow(t, sweep2.x));
		if (sweep2.y > 1.5) b += (ridge(p.z) - 0.75) * sweep2.z * smoothstep(0.0, 0.12, t);
		else if (sweep2.y > 0.5) b += sin(p.z * 0.62) * sweep2.z * smoothstep(0.0, 0.2, t);
		float d = h - b;
		if (sweep2.y > 0.5) { // second, lighter layer behind the first
			float b2 = b + sweep2.z * 0.9 + 0.12; if (sweep2.y > 1.5) b2 = mix(sweep.x, sweep.y, pow(t, sweep2.x)) + 0.30 + (ridge(p.z * 0.8 + 31.0) - 0.65) * sweep2.z * smoothstep(0.0, 0.12, t); else b2 += sin(p.z * 0.43 + 1.3) * sweep2.z * 0.6;
			c = mix(c, c_b, cov(h - b2, ph) * step(0.001, t));
		}
		if (sweep2.w > 0.0) c = mix(c, c_b, cov(d - sweep2.w / dims.z, ph));
		c = mix(c, c_a, cov(d, ph));
	}
	if (cheat.x < 5.0) c = mix(c, c_a, cov(abs(h - 0.5 * (cheat.x + cheat.y)) - 0.5 * (cheat.y - cheat.x), ph));
	if (cheat.z < 5.0) c = mix(c, c_b, cov(abs(h - 0.5 * (cheat.z + cheat.w)) - 0.5 * (cheat.w - cheat.z), ph));
	if (nose_x > 0.0) c = mix(c, c_a, cov(p.z - nose_x - 0.5 * h * dims.z, px));
	if (diag.x < 5.0) {
		float d = diag.x * L + diag.y * (p.y - dims.y) - p.z;
		c = mix(c, c_tail, cov(d, px));
		for (int i = 0; i < int(diag.w); i++) { float o = diag.z * (1.6 * float(i) + 1.1); c = mix(c, i == 1 ? c_a : c_b, cov(abs(d - o) - diag.z * 0.5, px)); }
	}
	if (on_tail) {
		vec3 t = c_tail; float v = clamp((p.y - fin.x) / (fin.z - fin.x), 0.0, 1.0);
		if (tail_mode < 0.5) t = c_tail;
		else if (tail_mode < 1.5) t = mix(c_tail, c_b, smoothstep(0.35, 1.05, v + (p.z - fin.y) / (fin.w - fin.y) * 0.35 - 0.2));
		else if (tail_mode < 2.5) { float r = length(vec2(p.z - fin.w - 0.5, p.y - fin.x + 0.6)); float w = (fin.z - fin.x) * 0.155; float k = r / w; t = mix(c_tail, c_b, clamp(floor(k) / 6.0, 0.0, 1.0)); t = mix(t, mix(c_tail, c_b, clamp((floor(k) + 1.0) / 6.0, 0.0, 1.0)), clamp((fract(k) - 1.0) * w / px + 1.0, 0.0, 1.0)); }
		else if (tail_mode < 3.5) { float w = (fin.z - fin.x) * 0.20; float k = (p.z - fin.y - abs(p.y - mix(fin.x, fin.z, 0.52)) * 0.75) / w; float a = cov((abs(fract(k) - 0.5) - 0.27) * w, px); t = mix(c_tail, c_a, a * step(1.0, k) * step(k, 4.0)); }
		else if (tail_mode < 4.5) { float w = (fin.z - fin.x) * 0.09; float k = (p.y - mix(fin.x, fin.z, 0.10)) / w; t = mix(c_tail, c_b, cov((abs(fract(k) - 0.5) - 0.25) * w, px) * step(0.0, k) * step(k, 3.0)); }
		else { float d = (p.y - mix(fin.x, fin.z, 0.95)) * 0.9 + (p.z - fin.w) * 1.0 + 2.2; t = mix(c_base, c_tail, cov(-d, px)); }
		c = t;
	}
	return c;
}

vec4 sdf_mark(sampler2D tex, vec2 uv, float hgt, float px) { // ink coverage; textures store 0.5 + distance / (height / 4)
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
	vec4 t = textureGrad(tex, uv, vec2(0.0), vec2(0.0)); vec4 d = (t - 0.5) * hgt * 0.25; px = min(px, hgt * 0.2);
	return clamp(d / max(px, 1e-5) + 0.5, 0.0, 1.0);
}

void fragment() {
	if (fade < 0.995) { float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))); if (n > fade) discard; }
	if (mid == 17 && blades < 0.5) discard;
	float px = max(length(dFdx(rp)), length(dFdy(rp)));
	vec3 p = rp; float side = p.x < 0.0 ? -1.0 : 1.0;
	vec3 alb = vec3(0.6); float rough = 0.42, metal = 0.0, coat = 0.0; vec3 emi = vec3(0.0); float spec = 0.5;
	float h = (p.y - dims.y) / dims.z;
	float coat_r = 0.10 + 0.05 * h11(seed * 7.0 + 1.0);     // how long ago it was polished
	bool painted = mid == 0 || mid == 3 || mid == 4 || mid == 13 || mid == 14;
	if (painted) {
		rough = 0.30 + 0.08 * h11(seed * 3.0 + 5.0); coat = 1.0;
		if (mid == 4) { alb = c_eng; }
		else if (mid == 13) { alb = c_tail; }
		else if (mid == 14) alb = scheme(p, px, false);
		else alb = scheme(p, px, mid == 3);
		float near = 1.0 - smoothstep(0.03, 0.12, px); // fine detail only where it can be resolved
		if (mid == 0) {
			// skin joints
			float seg = dims.x / 11.0; float jl = line((fract(p.z / seg + 0.5) - 0.5) * seg, 0.012, px) + 0.7 * line(arc - dims.z * 0.98, 0.010, px) + 0.7 * line(arc + dims.z * 0.72, 0.010, px);
			alb *= 1.0 - 0.32 * clamp(jl, 0.0, 1.0);
			// titles, registration
			if (title_rect.z > 0.0) { float u = (p.z - title_rect.x) / title_rect.z; if (side > 0.0) u = 1.0 - u; float a = sdf_mark(title_tex, vec2(u, 0.5 - (arc - title_rect.y) / title_rect.w), title_rect.w, px).r; alb = mix(alb, c_title, a); }
			if (reg_rect.z > 0.0) { float u = (p.z - reg_rect.x) / reg_rect.z; if (side > 0.0) u = 1.0 - u; float a = sdf_mark(reg_tex, vec2(u, 0.5 - (arc - reg_rect.y) / reg_rect.w), reg_rect.w, px).r; float lum = a > 0.001 ? dot(scheme(vec3(p.x, dims.y + reg_rect.y, reg_rect.x + reg_rect.z * 0.5), 0.02, false), vec3(0.3, 0.6, 0.1)) : 0.0; alb = mix(alb, lum > 0.22 ? vec3(0.03, 0.035, 0.05) : vec3(0.85), a); }
			// doors
			float in_door = 0.0; float y = p.y - dims.y;
			for (int i = 0; i < n_doors; i++) {
				vec4 d = doors[i]; float k = door_kind[i]; if ((k == 2.0 || k == 5.0) && side > 0.0) continue; if (k == 4.0 && side < 0.0) continue;
				vec2 q = vec2(p.z - d.x, y - d.y - d.w * 0.5); if (abs(q.x) > d.z || abs(q.y) > d.w) continue;
				float s = rbox(q, vec2(d.z, d.w) * 0.5, k >= 4.0 ? 0.10 : 0.16);
				if (k < 2.5) in_door = max(in_door, step(s, 0.07));
				float lum = dot(alb, vec3(0.33)); vec3 lc = lum > 0.12 ? alb * 0.35 : alb + 0.18;
				alb = mix(alb, lc, line(s, 0.028, px) * 0.85);
				if (k < 2.5) { float wd = rbox(q - vec2(0.0, d.w * 0.22), vec2(0.075, 0.11), 0.06); alb = mix(alb, vec3(0.015), cov(wd, px)); alb = mix(alb, lc, line(q.y + d.w * 0.02, 0.03, px) * step(abs(q.x - d.z * 0.22 * side), 0.09) * near); }
			}
			// cabin windows
			for (int i = 0; i < n_win; i++) {
				vec4 r = win_rows[i]; if (p.z < r.x || p.z > r.y || in_door > 0.5) continue;
				float u = (p.z - r.x) / r.w; float id = floor(u) + side * 200.0 + float(i) * 731.0; vec2 q = vec2((fract(u) - 0.5) * r.w, y - r.z);
				if (abs(q.y) > win_size.y) continue;
				float s = rbox(q, win_size * 0.5, win_size.x * 0.46); float g = cov(s, px); float fr = cov(s - 0.028, px);
				// the pane lies 14 mm behind the skin in a rounded rim, the cabin wall another hand behind it
				float deep = 1.0 - smoothstep(0.008, 0.035, px); vec3 rimlit = vec3(0.0); vec2 back = vec2(0.0);
				if (deep > 0.01) {
					vec3 az = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz); vec3 ay = normalize(cross(NORMAL, az)); if ((INV_VIEW_MATRIX * vec4(ay, 0.0)).y < 0.0) ay = -ay;
					vec2 par = vec2(dot(VIEW, az), dot(VIEW, ay)) / max(dot(VIEW, NORMAL), 0.25); vec2 qi = q - par * 0.014; float si = rbox(qi, win_size * 0.5, win_size.x * 0.46); float pane_ = cov(max(s, si), px);
					rimlit = vec3((g - pane_) * deep * (q.y > 0.0 ? 0.10 : 0.42)); back = q - par * 0.16; g = mix(g, pane_, deep); NORMAL = normalize(NORMAL - (az * q.x + ay * q.y) / (length(q) + 0.01) * 0.55 * line(s - 0.006, 0.016, px) * deep);
				}
				float far = smoothstep(0.25, 0.7, px / r.w); float band = cov(abs(q.y) - win_size.y * 0.5, px) * win_size.x / r.w * 0.9; g = mix(g, band, far); fr = mix(fr, band, far);
				float rnd = h11(id + seed * 17.0); float shade = rnd > 0.72 ? (rnd - 0.72) * 3.2 : 0.0; // lowered blinds
				float blind = step(win_size.y * (0.5 - shade), q.y) * (1.0 - far);
				alb = mix(alb, alb * 0.55 + 0.05, fr * 0.8); alb = mix(alb, rimlit * 0.8, step(0.001, rimlit.r)); vec3 dark = vec3(0.012, 0.014, 0.018) + deep * (vec3(0.040, 0.037, 0.032) * smoothstep(0.02, 0.10, back.y) + vec3(0.020, 0.022, 0.030) * smoothstep(-0.02, -0.09, back.y) * step(0.4, h11(id * 3.1 + seed)));
				vec3 pane = mix(dark, vec3(0.42, 0.41, 0.38) * (0.8 + 0.2 * h11(id)), blind); alb = mix(alb, pane, g); rough = mix(rough, 0.10 + 0.12 * h11(id + 4.0), g); coat *= 1.0 - g * 0.8;
				float lit = cabin * (0.55 + 0.6 * h11(id * 1.7 + 3.0 + seed)) * step(0.10, h11(id * 2.3 + seed)) * mix(1.0, 0.25, blind);
				emi += vec3(1.0, 0.80, 0.55) * lit * g * 1.5;
			}
			// flight deck glazing
			if (p.z < ck_rect.y) {
				vec2 uv = vec2((p.z - ck_rect.x) / (ck_rect.y - ck_rect.x), (ck_rect.w - arc) / (ck_rect.w - ck_rect.z));
				if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
					vec4 t = textureLod(ck_tex, uv, 0.0); float d = (0.5 - t.a) * 0.24; float g = cov(d, px); float fr = cov(d - 0.045, px);
					alb = mix(alb, vec3(0.10, 0.105, 0.11), fr * 0.92); alb = mix(alb, vec3(0.010, 0.013, 0.017), g); rough = mix(rough, 0.05, g); spec = mix(spec, 0.75, g);
					vec3 n = normalize(t.rgb * 2.0 - 1.0); n.x *= side; NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz), g * 0.65));
					emi += vec3(0.9, 0.55, 0.30) * g * cabin * 0.10 * smoothstep(0.6, 0.0, uv.y);
				}
			}
			// weathering: soft streaks below doors and wing root, darker keel
			float n = vnoise(vec2(p.z * 0.9, p.y * 3.0)) * 0.6 + vnoise(vec2(p.z * 5.0, p.y * 1.3)) * 0.4;
			alb *= 1.0 - dirt * 0.16 * smoothstep(-0.3, -1.0, h) * n; alb *= 1.0 - dirt * 0.05 * n;
			// the airflow draws everything aft: oil and grime from the wheel wells and drains in long thin lines under the belly, soot on the tail cone round the auxiliary turbine
			float fz = p.z / dims.x; float run = vnoise(vec2(p.z * 0.16, arc * 8.0)) * 0.65 + vnoise(vec2(p.z * 0.5, arc * 21.0)) * 0.35;
			alb *= 1.0 - dirt * 0.62 * smoothstep(0.46, 0.80, run) * smoothstep(-0.42, -0.90, h) * smoothstep(0.40, 0.52, fz) * (1.0 - 0.6 * smoothstep(0.6, 0.95, fz));
			alb = mix(alb, vec3(0.05, 0.046, 0.042), dirt * 0.75 * smoothstep(0.962, 0.998, fz + (run - 0.5) * 0.02));
			// the keel goes grey, some more than others; hatches, drains and service panels low on the body, each with its outline, a small notice and a stain behind it
			alb = mix(alb, vec3(0.20, 0.19, 0.175), dirt * 0.36 * smoothstep(-0.55, -1.0, h) * (0.55 + 0.45 * n));
			if (near > 0.01 && h < 0.25) {
				vec2 hw = vec2(p.z / 1.55, arc / 0.78); vec2 hc = floor(hw); float hr = h21(hc * 1.7 + 11.0 + side * 3.0);
				if (hr > 0.52 && in_door < 0.5) {
					vec2 hq = (fract(hw) - 0.5) * vec2(1.55, 0.78); vec2 hb = vec2(0.10 + 0.24 * h21(hc + 5.0), 0.08 + 0.14 * h21(hc + 7.0)); hq.x += 0.30; float hs = rbox(hq, hb, 0.035); float lum = dot(alb, vec3(0.33)); vec3 ink = lum > 0.10 ? alb * 0.42 : alb + 0.12;
					alb *= 1.0 + 0.05 * (h21(hc + 23.0) - 0.5) * cov(hs, px); alb = mix(alb, ink, 0.75 * line(hs, 0.012, px) * near); if (hr > 0.86) alb = mix(alb, vec3(0.45, 0.04, 0.03), 0.8 * line(hs - 0.035, 0.014, px) * near);
					vec2 nq = hq - vec2(hb.x + 0.13, 0.0); float note = step(abs(nq.x), 0.075) * step(abs(nq.y), 0.045) * step(0.45, fract(nq.y / 0.026)) * step(0.25, h21(floor(nq / vec2(0.011, 0.026)) + hc)); alb = mix(alb, ink, 0.7 * note * (1.0 - smoothstep(0.004, 0.014, px)));
					float tail_ = hq.x - hb.x; float reach = 0.5 + 0.8 * h21(hc + 31.0); alb *= 1.0 - dirt * 0.42 * step(0.0, tail_) * smoothstep(reach, 0.0, tail_) * smoothstep(hb.y, hb.y * 0.2, abs(hq.y + 0.02)) * (0.4 + 0.6 * vnoise(vec2(p.z * 1.2, arc * 40.0))) * step(0.68, h21(hc + 41.0) + 0.2 * dirt);
				}
			}
			// rain drags dust down from the door sills and window frames
			float drip = smoothstep(0.62, 0.90, vnoise(vec2(p.z * 5.5, p.y * 0.35 + seed))) * smoothstep(0.35, 0.05, h) * smoothstep(-0.65, -0.15, h); alb *= 1.0 - dirt * 0.17 * drip * near;
			// radome: another workshop, another batch of paint, and a joint all round
			float rd = dims.x * 0.034; alb *= 1.0 - 0.045 * cov(p.z - rd, px); alb *= 1.0 - 0.45 * line(p.z - rd, 0.014, px);
			// thin skin on frames and stringers is never quite flat: the mirrored horizon wobbles from plate to plate
			if (near > 0.01) {
				vec2 w = vec2(p.z / 0.53, arc / 0.62); vec2 cell = floor(w); vec2 b = (fract(w) - 0.5) * (0.010 + 0.014 * h21(cell + seed)); vec2 lo = vec2(vnoise(w * 0.31), vnoise(w * 0.27 + 9.0)) - 0.5;
				vec2 t = (b * 0.7 + lo * 0.022) * near; vec3 ax = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz; NORMAL = normalize(NORMAL + ax * t.x + normalize(cross(NORMAL, ax)) * t.y * side);
				vec2 st = vec2(p.z / 0.53, arc / 0.205); vec2 sb = (fract(st) - 0.5) * (0.004 + 0.007 * h21(floor(st) + seed + 3.0)) * (1.0 - smoothstep(0.012, 0.05, px)); NORMAL = normalize(NORMAL + ax * sb.x + normalize(cross(NORMAL, ax)) * sb.y * side);
				vec2 plate = floor(vec2(p.z / (dims.x / 11.0) + 0.5, arc / (dims.z * 0.85) + 20.0)); float pr = h21(plate + seed); alb *= 1.0 + (pr - 0.5) * 0.045; float redone = step(0.94, h21(floor(vec2(p.z / 1.06, arc / 0.62)) + seed * 3.0 + 50.0)) * (1.0 - in_door);
				alb = mix(alb, alb * vec3(0.97, 0.965, 0.93) + 0.012, redone); coat_r += (0.07 * pr + 0.05 * redone + 0.10 * dirt * n) * near; rough += 0.09 * (h21(plate + 9.0) - 0.5) * near;
			}
		}
		if (mid == 3 && emblem_rect.z > 0.0) {
			vec2 uv = vec2((p.z - emblem_rect.x) * (emblem_rect.w > 0.5 ? -side : 1.0), emblem_rect.y - p.y) / emblem_rect.z + 0.5; vec4 m = sdf_mark(emblem_tex, uv, emblem_rect.z, px);
			alb = mix(alb, c_em1, m.r); alb = mix(alb, c_em2, m.g);
		}
		if (mid == 3) emi += alb * logo * g_night * 0.55 * smoothstep(fin.x - 1.0, fin.x + 1.0, p.y) * (1.0 - 0.45 * clamp((p.y - fin.x) / (fin.z - fin.x), 0.0, 1.0));
		if (mid == 4) { // cowling: joints where the fan doors and the reverser meet, latches along the bottom, a red line that means keep away
			float cj = line((fract(p.z / 1.62 + 0.21) - 0.5) * 1.62, 0.014, px); alb *= 1.0 - 0.38 * clamp(cj, 0.0, 1.0); alb *= 1.0 + (h21(vec2(floor(p.z / 1.62 + 0.71), side + seed)) - 0.5) * 0.05; vec2 wv = vec2(p.z / 0.42, arc / 0.38);
			vec2 wb = (fract(wv) - 0.5) * 0.012 * near; vec3 ax4 = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz; NORMAL = normalize(NORMAL + ax4 * wb.x + normalize(cross(NORMAL, ax4) + 1e-5) * wb.y); coat_r += 0.08 * dirt;
			float s4 = vnoise(p.zy * vec2(0.5, 7.0)) * 0.6 + vnoise(p.zy * vec2(1.4, 19.0)) * 0.4; alb *= 1.0 - dirt * 0.30 * smoothstep(0.35, 0.8, s4); }
		if (mid == 14) alb *= 1.0 - dirt * 0.22 * (0.4 + 0.6 * vnoise(vec2(p.z * 0.8, p.x * 2.5)));
	} else if (mid == 1 || mid == 16) {
		alb = mid == 1 ? vec3(0.50, 0.525, 0.545) : mix(c_base, vec3(0.62), 0.55); rough = 0.40; coat = 0.35;
		float x = abs(p.x); float a = abs(arc);
		float rib = line((fract(x / 1.35) - 0.5) * 1.35, 0.014, px) * step(0.14, a) * step(a, 0.62); float sp1 = 0.0;
		float ax = max(fwidth(arc), 1e-5); sp1 = clamp((0.0012 + ax * 0.5 - min(abs(a - 0.15), abs(a - 0.615))) / ax, 0.0, 1.0) * min(1.0, 0.0024 / ax);
		alb *= 1.0 - 0.28 * clamp(rib + sp1, 0.0, 1.0);
		float n = vnoise(vec2(x * 2.2, p.z * 0.55)) * 0.6 + vnoise(vec2(x * 9.0, p.z * 0.9)) * 0.4; alb *= 1.0 - dirt * 0.22 * n * smoothstep(0.1, 0.9, a);
		// plates of slightly different metal and age, fuel and oil drawn back over them, walkway edge near the root
		vec2 pl = vec2(x / 2.7, a * 3.2 + step(0.15, a) * 7.0 + step(0.615, a) * 13.0); alb *= 1.0 + (h21(floor(pl) + seed + step(0.0, p.x) * 31.0) - 0.5) * 0.10 * (1.0 - smoothstep(0.15, 0.8, px));
		float st = vnoise(vec2(x * 5.0, p.z * 0.22 + seed)) * 0.6 + vnoise(vec2(x * 17.0, p.z * 0.4)) * 0.4; alb *= 1.0 - dirt * 0.34 * smoothstep(0.50, 0.85, st) * smoothstep(0.30, 0.95, a); rough += 0.10 * st;
		if (arc < 0.0) { // tank covers in a row under the wing, stained where they weep
			alb *= 0.93; vec2 tq = vec2((fract(x / 0.68) - 0.5) * 0.68, (a - 0.36) * 4.5); float ts = length(tq / vec2(0.20, 0.30)) - 1.0; float tn = 1.0 - smoothstep(0.03, 0.12, px); alb *= 1.0 - 0.30 * line(ts * 0.2, 0.014, px) * tn; float weep = step(0.78, h21(vec2(floor(x / 0.68), seed * 9.0 + step(0.0, p.x)))) * smoothstep(0.12, 0.0, abs(tq.x)) * smoothstep(0.0, 0.05, a - 0.40) * smoothstep(0.95, 0.45, a); alb *= 1.0 - dirt * 0.45 * weep;
		}
		coat_r = 0.20;
	} else if (mid == 2) { alb = vec3(0.80, 0.81, 0.82); metal = 1.0; rough = 0.20 + 0.12 * vnoise(p.zx * 6.0); }
	else if (mid == 24) { alb = vec3(0.68, 0.70, 0.72); metal = 0.85; rough = 0.34; }
	else if (mid == 5) { alb = vec3(0.022); rough = 0.85; }
	else if (mid == 6) { alb = vec3(0.028, 0.028, 0.030); rough = 0.88; spec = 0.3; }
	else if (mid == 7) { alb = vec3(0.60, 0.61, 0.60); rough = 0.38; metal = 0.15; }
	else if (mid == 8) { alb = vec3(0.55, 0.56, 0.56); metal = 0.55; rough = 0.42; float a = fract(arc * 9.0) - 0.5; float ho = 1.0 - smoothstep(0.17, 0.22, abs(a)); alb *= 1.0 - 0.75 * ho * (1.0 - smoothstep(0.01, 0.06, px)); }
	else if (mid == 9) { alb = vec3(0.36, 0.33, 0.30); metal = 0.9; rough = 0.42; }
	else if (mid == 10) { alb = mix(vec3(0.16, 0.165, 0.175), vec3(0.30, 0.31, 0.33), smoothstep(0.3, 1.0, arc)); metal = 0.75; rough = 0.36; }
	else if (mid == 11) { alb = vec3(0.055, 0.058, 0.065); rough = 0.35; coat = 0.4; float k = fract(arc); alb = mix(alb, vec3(0.85), smoothstep(0.0, 0.03, k) * (1.0 - smoothstep(0.10, 0.13, k))); }
	else if (mid == 15) { vec3 lc = ex == 0 ? vec3(1.0, 0.05, 0.03) : ex == 1 ? vec3(0.03, 1.0, 0.25) : ex == 3 ? vec3(1.0, 0.06, 0.03) : vec3(1.0, 0.95, 0.85); float on = ex == 0 ? lens.x : ex == 1 ? lens.y : ex == 2 ? lens.z : lens.w; alb = mix(vec3(0.35), lc, 0.45) * 0.6; rough = 0.12; emi = lc * on * 6.0; }
	else if (mid == 17) { alb = arc > 0.93 ? vec3(0.75, 0.62, 0.12) : vec3(0.075, 0.078, 0.085); rough = 0.42; coat = 0.3; }
	else if (mid == 18) { float r = arc; alb = mix(vec3(0.07, 0.072, 0.078), vec3(0.17, 0.175, 0.185), smoothstep(0.35, 1.0, r)); if (r < 0.27) alb = vec3(0.13); metal = 0.6; rough = 0.5; }
	else if (mid == 19) { alb = vec3(0.030, 0.031, 0.034); rough = 0.55; }
	else if (mid == 20) { alb = vec3(0.86, 0.87, 0.88); metal = 1.0; rough = 0.12; }
	else if (mid == 21) { alb = vec3(0.46, 0.475, 0.49); rough = 0.45; }
	else if (mid == 22) { float k = p.z * 22.0; alb = vec3(0.10) * (0.4 + 0.6 * step(0.5, fract(k))); metal = 0.5; rough = 0.6; }
	else if (mid == 23) { alb = vec3(0.52, 0.54, 0.56); rough = 0.40; coat = 0.5; }
	if (soot > 0.0) { float n = vnoise(p.zy * 0.7 + seed) * 0.6 + vnoise(p.zx * 2.1) * 0.4; float k = clamp(soot * 1.7 - n, 0.0, 1.0); alb = mix(alb, vec3(0.018, 0.016, 0.015), k); rough = mix(rough, 0.95, k); coat *= 1.0 - k; metal *= 1.0 - k; emi *= 1.0 - k; }
	if (glow > 0.0) emi += alb * vec3(1.0, 0.42, 0.12) * glow;
	float wet = g_wetness * (1.0 - metal) * 0.45; rough = mix(rough, 0.16, wet); alb *= 1.0 - 0.10 * wet;
	ALBEDO = alb; METALLIC = metal; ROUGHNESS = rough; SPECULAR = spec; EMISSION = emi + murk((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD); CLEARCOAT = coat; CLEARCOAT_ROUGHNESS = clamp(coat_r, 0.08, 0.26);
	AO = mix(0.55, 1.0, smoothstep(-0.2, 2.2, p.y)); AO_LIGHT_AFFECT = 0.0;
}
