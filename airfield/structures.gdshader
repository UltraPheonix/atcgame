shader_type spatial;
// Buildings and equipment. One material: COLOR = paint (sRGB) + night glow, UV2.x = surface pattern, UV2.y = its parameter.
render_mode diffuse_burley;

global uniform float g_night;
uniform float power = 1.0; uniform float fog_day = 0.0;      // of what is lit from inside (GLOW), see af_signs.gd
global uniform float g_wetness;
#include "res://world/murk.gdshaderinc"
#include "res://world/photo.gdshaderinc"
#include "res://world/relief.gdshaderinc"
global uniform float snow_cover;   // 0..1, set by field/world/field_surface.gd
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zinc_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform float zinc_s = 0.4167;     // weathered sheet metal
uniform sampler2D cast_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform sampler2D cast_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; uniform float cast_s = 0.369;    // concrete out of a form
uniform sampler2D felt_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform float felt_s = 0.0526;    // roofing felt, 19 m of it
uniform sampler2D bark_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform sampler2D bark_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; uniform float bark_s = 1.0;

varying vec3 wp;
varying vec3 wn;
varying flat float pat;
varying flat float par;
varying flat vec4 inst;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	pat = UV2.x; par = UV2.y;
	inst = INSTANCE_CUSTOM; // zero for plain meshes; MultiMesh instances carry rgb = tint for painted parts
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Slopes of folded sheet, dh/du, faded out before a fold is smaller than two pixels. w = pitch in metres
float flank(float a, float c, float r) { return smoothstep(r, r * 0.35, abs(a - c)); }

// What you see through a lit glass wall: floor, ceiling with light lines, columns, a back wall with shops, people.
vec3 interior(vec3 p, vec3 dir, vec3 nrm, float fh, float px) {
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), nrm));
	vec3 r = vec3(dot(dir, t), dir.y, -dot(dir, nrm)); r.z = max(r.z, 0.02);
	vec3 o = vec3(dot(p, t), p.y - 4.2, 0.0);
	float floor_y = floor(o.y / fh) * fh; float cell = floor(o.y / fh);
	float DEP = 17.0;
	float ty = r.y > 0.0 ? (floor_y + fh - 0.35 - o.y) / r.y : (floor_y - o.y) / min(r.y, -0.001);
	float tz = DEP / r.z;
	float d = max(min(ty, tz), 0.0);
	vec3 h = o + r * d;
	vec3 c;
	if (ty < tz) {
		if (r.y > 0.0) c = vec3(0.62, 0.58, 0.52) + 1.9 * smoothstep(0.42, 0.47, abs(fract(h.x / 4.5) - 0.5)) + 0.9 * smoothstep(0.40, 0.46, abs(fract(h.z / 5.0) - 0.5));
		else c = vec3(0.30, 0.27, 0.235) * (0.75 + 0.5 * hash(floor(vec2(h.x, h.z) / 0.9)));
	} else {
		vec2 sh = floor(vec2(h.x / 7.0, cell));
		float k = hash(sh + 3.0);
		c = mix(vec3(0.60, 0.50, 0.38), vec3(0.42, 0.50, 0.56), step(0.55, k)) * (0.6 + 0.8 * hash(sh + 11.0));
		float sign_band = step(0.62, fract((h.y - floor_y) / fh)) * step(fract((h.y - floor_y) / fh), 0.76) * step(0.4, k);
		c += sign_band * vec3(1.2, 1.0, 0.75) * step(0.12, abs(fract(h.x / 7.0) - 0.5));
	}
	// columns and people stand between the glass and the back wall
	float tc = 6.0 / r.z;
	if (tc < d) { float x = o.x + r.x * tc; if (abs(fract(x / 9.0) - 0.5) > 0.465) { c = vec3(0.62, 0.60, 0.57); d = tc; } }
	if (px < 0.22) for (int i = 0; i < 2; i++) {
		float tp = (2.4 + 3.1 * float(i)) / r.z;
		if (tp < d) {
			vec2 q = vec2(o.x + r.x * tp, o.y + r.y * tp - floor_y);
			float id = floor(q.x / 0.75); float u = fract(q.x / 0.75) - 0.5;
			if (hash(vec2(id, cell + float(i) * 7.0)) > 0.82 && q.y > 0.0 && q.y < 1.72 && abs(u) < (q.y > 1.45 ? 0.13 : 0.27))
				c = mix(vec3(0.07, 0.075, 0.09), vec3(0.24, 0.13, 0.10), hash(vec2(id, 5.0)));
		}
	}
	return c * exp(-d * 0.018);
}

void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float glow = COLOR.a;
	if (inst.r + inst.g + inst.b > 0.01 && (int(pat + 0.5) == 6 || int(pat + 0.5) == 16)) base *= pow(inst.rgb, vec3(2.2));
	vec2 px = max(fwidth(UV), vec2(1e-4));
	vec4 nz = texture(noise, wp.xz / 31.0 + wp.y * 0.013);
	vec4 streak = texture(noise, vec2((wp.x + wp.z) / 9.0, wp.y / 70.0));
	float rough = 0.8, metal = 0.0, spec = 0.4; vec3 emis = vec3(0.0); vec3 col = base; vec3 nw = normalize(wn);
	if (!FRONT_FACING) nw = -nw;
	float up = clamp(nw.y, 0.0, 1.0);
	int k = int(pat + 0.5);
	// the surface's own directions along u and v, and how it is tilted there (hu, hv = slopes)
	vec3 ex = dFdx(wp), ey = dFdy(wp); vec2 ux = dFdx(UV), uy = dFdy(UV); float det = ux.x * uy.y - uy.x * ux.y; float hu = 0.0, hv = 0.0;
	vec3 tu = abs(det) > 1e-12 ? normalize((ex * uy.y - ey * ux.y) / det) : normalize(cross(vec3(0.0, 1.0, 0.001), nw)); vec3 tv = abs(det) > 1e-12 ? normalize((ey * ux.x - ex * uy.x) / det) : cross(nw, tu);
	float bigpx = max(px.x, px.y); vec3 age = vec3(1.0); float worn = 0.0;
	if (k != 3 && k != 5 && k != 7 && k != 9 && k != 12 && k != 15) { age = photo_tone(zinc_a, UV * zinc_s, ux * zinc_s, uy * zinc_s); vec3 wide = photo_tone(zinc_a, UV.yx * zinc_s * 0.13 + 0.4, ux.yx * zinc_s * 0.13, uy.yx * zinc_s * 0.13); age *= mix(vec3(1.0), wide, 0.8); worn = age.g - 1.0; }
	if (k == 1) { // standing seam roof
		float s = rl_line(UV.x, 0.6, 0.05, px.x), sh = rl_line(UV.x + 0.05, 0.6, 0.06, px.x);
		float sheet = hash(vec2(floor(UV.x / 0.6), 1.0)) - 0.5;
		float lap = rl_line(UV.y, 9.0, 0.06, px.y);
		// rain washes dust down the slope: thin streaks from ridge to gutter, darker towards the eaves; bays were laid in different weeks
		float run = texture(noise, vec2(UV.x / 2.6, UV.y / 95.0)).r; float bay = hash(vec2(floor(UV.x / 9.0), floor(UV.y / 9.0) + 5.0)) - 0.5; float bs = 1.0 - smoothstep(3.0, 9.0, max(px.x, px.y));
		col = base * (1.0 + 0.10 * s - 0.22 * sh - 0.16 * lap + sheet * 0.09 * (1.0 - smoothstep(0.3, 1.2, px.x)) + bay * 0.07 * bs + (run - 0.5) * 0.24 + (nz.r - 0.5) * 0.06 - 0.08 * smoothstep(0.55, 0.9, nz.g));
		rough = 0.40 + 0.22 * run - 0.45 * worn; spec = 0.5; metal = 0.40; col *= mix(vec3(1.0), age, 0.7);
		// seams stand 25 mm high; between them the thin sheet is never quite flat, so the mirrored sky wanders from bay to bay
		hu = 1.6 * rl_joint(UV.x, 0.6, 0.030, px.x) * -1.0; float flat_ = 1.0 - smoothstep(0.25, 1.2, px.x); hu += ((sheet + 0.3 * sin(UV.y * 0.9 + sheet * 40.0)) * 0.020 + (fract(UV.x / 0.6) - 0.5) * 0.030) * flat_; hv = sin(UV.y * 1.7 + sheet * 60.0) * 0.008 * flat_; rough += 0.08 * (1.0 - flat_);
	} else if (k == 2) { // ribbed cladding
		float w = 0.33, a = fract(UV.x / w), f = 1.0 - smoothstep(0.08, 0.30, px.x);
		col = base * (1.0 + (nz.r - 0.5) * 0.14 - 0.10 * smoothstep(0.5, 0.8, streak.r) - f * 0.22 * smoothstep(0.30, 0.0, abs(a - 0.12)));
		col *= 1.0 - 0.35 * rl_line(UV.y, 6.0, 0.05, px.y); col *= 1.0 + (hash(floor(UV / vec2(0.99, 6.0)) + 3.0) - 0.5) * 0.06 * (1.0 - smoothstep(0.4, 1.4, px.x)) - 0.13 * smoothstep(1.4, 0.0, wp.y + nz.g * 0.5);   // sheets from several batches, mud thrown up at the foot
		col *= 1.0 - 0.20 * rl_streak(UV.x, mod(-UV.y, 6.0), 5.0, floor(UV.x / 40.0)) * (1.0 - smoothstep(0.2, 0.9, bigpx)); vec2 sh_ = rl_sheet(floor(UV / vec2(0.99, 6.0)), fract(UV / vec2(0.99, 6.0)), 0.012, px.x / 0.99);
		rough = 0.52 - 0.45 * worn + 0.12 * (hash(floor(UV / vec2(0.99, 6.0)) + 8.0) - 0.5); col *= mix(vec3(1.0), age, 0.75);
		hu = 0.75 * (flank(a, 0.10, 0.075) - flank(a, 0.52, 0.075)) * f; hv = 0.5 * rl_joint(UV.y, 6.0, 0.02, px.y); hu += sh_.x; hv += sh_.y; rough += 0.10 * (1.0 - f);   // trapezoid ribs 35 mm deep
	} else if (k == 3) { // curtain wall with a lit interior
		vec3 dir = normalize(wp - CAMERA_POSITION_WORLD);
		vec3 in_c = interior(wp, dir, nw, max(par, 2.5), px.x);
		float m = max(rl_line(UV.x, 1.5, 0.07, px.x), rl_line(wp.y - 4.2, max(par, 2.5) * 0.5, 0.09, max(fwidth(wp.y), 1e-4)));
		float slab = rl_line(wp.y - 4.2, max(par, 2.5), 0.55, max(fwidth(wp.y), 1e-4));
		m = max(m, slab);
		float tint = 0.9 + 0.2 * hash(floor(vec2(UV.x / 1.5, (wp.y - 4.2) / (max(par, 2.5) * 0.5))));
		col = mix(in_c * 0.16 * base * 2.0, base * 0.55, m * 0.85);
		// no two panes hang quite alike and each one is bent a little: the mirrored sky breaks at every joint
		vec2 pc = vec2(UV.x / 1.5, (wp.y - 4.2) / (max(par, 2.5) * 0.5)); vec2 pi = floor(pc); vec2 pb = (vec2(hash(pi), hash(pi + 31.0)) - 0.5) * 0.020 + (fract(pc) - 0.5) * 0.012; pb *= 1.0 - smoothstep(0.3, 1.0, max(px.x, px.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw + cross(vec3(0.0, 1.0, 0.0), nw) * pb.x + vec3(0.0, pb.y, 0.0)), 0.0)).xyz);
		emis = in_c * vec3(1.0, 0.74, 0.46) * (1.0 - m) * glow * (g_night * 0.62 + 0.030);
		rough = mix(0.035 + 0.01 * tint, 0.5, m); spec = mix(1.0, 0.5, m); metal = mix(0.42 * tint, 0.0, m);
	} else if (k == 4) { // precast panels, splashed at the foot, streaked under the ledges
		float j = max(rl_line(UV.x, 3.0, 0.03, px.x), rl_line(UV.y, 3.0, 0.03, px.y));
		col = base * (1.0 + (hash(floor(UV / 3.0)) - 0.5) * 0.07 + (nz.r - 0.5) * 0.18 - 0.16 * smoothstep(0.55, 0.85, streak.r)) * (1.0 - 0.4 * j) * (1.0 - 0.26 * smoothstep(1.5, 0.0, wp.y + nz.g * 0.6));
		vec2 po = vec2(hash(floor(UV / 3.0) + 3.0), hash(floor(UV / 3.0) + 9.0)) * 5.0; col *= mix(vec3(1.0), photo_tone(cast_a, UV * cast_s + po, ux * cast_s, uy * cast_s), 0.9); vec2 cn = textureGrad(cast_n, UV * cast_s + po, ux * cast_s, uy * cast_s).rg * 2.0 - 1.0; hu = -cn.x * 0.9 + 0.9 * rl_joint(UV.x, 3.0, 0.02, px.x); hv = cn.y * 0.9 + 0.9 * rl_joint(UV.y, 3.0, 0.02, px.y);   // every panel cast on its own
	} else if (k == 5) { // luminous
		col = base * 0.8; emis = base * mix(0.03, 1.0, max(g_night, fog_day)) * power * max(glow, 0.2) * 1.5 * (0.80 + 0.35 * nz.b); rough = 0.4;   // tubes behind a painted sheet: even, not blinding
	} else if (k == 6) { // paint
		// painted steel: strong colours bleach in the sun, rain leaves streaks, mud splashes the foot
		float gy = dot(base, vec3(0.30, 0.59, 0.11)); col = mix(base, vec3(gy * 1.15 + 0.02), 0.14 + 0.16 * nz.g); col *= 1.0 + (nz.r - 0.5) * 0.12 - 0.12 * smoothstep(0.5, 0.85, streak.r) - 0.16 * smoothstep(0.7, 0.0, wp.y); rough = 0.40 + 0.16 * nz.b - 0.6 * worn; spec = 0.5; col *= mix(vec3(1.0), age, 0.55); float dent = 1.0 - smoothstep(0.1, 0.5, bigpx); hu = (nz.b - 0.5) * 0.012 * dent; hv = (nz.g - 0.5) * 0.012 * dent;
	} else if (k == 7) { // punched windows: 15 cm deep in the wall, a frame, a sill that drips, random rooms lit at night
		vec2 ch = vec2(1.8, max(par, 2.8)); vec2 cell = floor(UV / ch); vec2 q = fract(UV / ch); vec2 m_ = (q - vec2(0.5, 0.525)) * ch; vec2 hf = vec2(0.40, 0.275) * ch; vec2 e = hf - abs(m_);
		float win = clamp(e.x / px.x + 0.5, 0.0, 1.0) * clamp(e.y / px.y + 0.5, 0.0, 1.0); win = mix(win, 0.42, smoothstep(0.6, 1.6, bigpx)); float near = 1.0 - smoothstep(0.08, 0.40, bigpx);
		vec3 dr = normalize(wp - CAMERA_POSITION_WORLD); vec4 hl = rl_hole(m_, hf, vec3(dot(dr, tu), dot(dr, tv) * sign(tv.y + 0.001), -dot(dr, nw)), 0.15); float pane = win * mix(1.0, hl.x, near); vec2 ie = hf - abs(hl.yz);
		float fr = max(1.0 - smoothstep(0.05, 0.05 + bigpx, min(ie.x, ie.y)), smoothstep(0.028 + bigpx * 0.5, 0.028 - bigpx * 0.5, abs(hl.y))) * near; float lit = step(0.52, hash(cell + 17.0)); float bl = step(0.6, hash(cell + 41.0)) * step(hf.y * (1.0 - 1.4 * hash(cell + 43.0)), hl.z) * near;
		vec3 wall = base * (1.0 + (nz.r - 0.5) * 0.14) * mix(vec3(1.0), age, 0.5); float under = (1.0 - q.y) * ch.y; wall *= 1.0 - 0.20 * rl_streak(UV.x, mod(0.25 * ch.y - q.y * ch.y, ch.y), 1.5, cell.y) * near - 0.26 * rl_foot(wp.y, UV.x);
		wall *= 1.0 - 0.30 * smoothstep(0.05, 0.0, abs(m_.y + hf.y + 0.03)) * step(abs(m_.x), hf.x + 0.05) * near;                                       // shadow under the sill
		vec3 glass = mix(vec3(0.020, 0.026, 0.032), vec3(0.30, 0.29, 0.26), bl) * hl.w; glass = mix(glass, base * 0.35, fr); col = mix(wall, mix(wall * 0.62 * hl.w, glass, step(0.5, hl.x) * near + 1.0 - near), win);
		emis = pane * (1.0 - fr) * lit * mix(vec3(1.0, 0.80, 0.52), vec3(0.62, 0.42, 0.24), bl) * g_night * (0.35 + 0.5 * hash(cell)) * mix(1.0, hl.w, near); rough = mix(0.8, 0.06, pane * (1.0 - fr)); metal = pane * 0.35 * (1.0 - fr) * (1.0 - bl); spec = mix(0.4, 0.9, pane);
		vec2 pb = rl_sheet(cell, q, 0.012, bigpx / 1.8) * pane; hu = pb.x; hv = pb.y;
	} else if (k == 8) { // flat roof membrane
		float j = max(rl_line(wp.x, 6.0, 0.10, max(fwidth(wp.x), 1e-4)), rl_line(wp.z, 12.0, 0.10, max(fwidth(wp.z), 1e-4)));
		col = base * (1.0 + (nz.r - 0.5) * 0.35 - 0.22 * smoothstep(0.45, 0.85, nz.g)) * (1.0 - 0.18 * j); rough = 0.9;
		vec2 fx = dFdx(wp.xz) * felt_s, fy = dFdy(wp.xz) * felt_s; vec3 felt = photo_tone(felt_a, wp.xz * felt_s, fx, fy); col *= felt * mix(vec3(1.0), photo_tone(cast_a, wp.zx * cast_s, dFdx(wp.zx) * cast_s, dFdy(wp.zx) * cast_s), 0.5); rough -= 0.35 * (felt.g - 1.0);   // sheets of roofing felt lapped over each other, silt where puddles dried

	} else if (k == 9) { // skylight
		float m = max(rl_line(UV.x, 1.75, 0.10, px.x), rl_line(UV.y, 1.5, 0.08, px.y));
		col = mix(vec3(0.035, 0.05, 0.06), base, m); rough = mix(0.04, 0.5, m); metal = mix(0.5, 0.0, m); spec = 0.9;
		emis = (1.0 - m) * vec3(1.0, 0.68, 0.36) * (0.16 + 0.26 * nz.r) * g_night * glow;
	} else if (k == 10) { // louvres
		float a = rl_line(UV.y, 0.25, 0.10, px.y); col = base * (1.0 - 0.6 * a) * mix(vec3(1.0), age, 0.6); rough = 0.6; hv = mix(0.55, 0.0, smoothstep(0.05, 0.16, px.y));
	} else if (k == 11) { // sectional doors
		float j = max(rl_line(UV.y, 0.6, 0.03, px.y), rl_line(UV.x, max(par, 1.0), 0.12, px.x));
		col = base * (1.0 - 0.45 * j) * (1.0 + (nz.r - 0.5) * 0.12 - 0.12 * smoothstep(0.5, 0.8, streak.r)) * mix(vec3(1.0), age, 0.6); rough = 0.5 - 0.5 * worn; hv = 0.8 * rl_joint(UV.y, 0.6, 0.02, px.y) + 0.05 * sin(UV.y * 62.8) * (1.0 - smoothstep(0.02, 0.05, px.y)); hu = (nz.b - 0.5) * 0.02;
	} else if (k == 12) { // solar panels
		float j = max(rl_line(UV.x, 1.0, 0.05, px.x), rl_line(UV.y, 1.7, 0.05, px.y));
		col = mix(vec3(0.010, 0.016, 0.040), vec3(0.35), j); rough = 0.10; spec = 0.8;
	} else if (k == 13) { rough = 0.22; metal = 0.9;
	} else if (k == 17) { vec2 bu = UV * vec2(0.84, 1.0) * bark_s; col = base * photo_tone(bark_a, bu, dFdx(bu), dFdy(bu)); vec2 bn = texture(bark_n, bu).rg * 2.0 - 1.0; hu = -bn.x; hv = bn.y; rough = 0.95; spec = 0.2;   // tree trunks
	} else if (k == 15) { col = base; rough = 0.05; spec = 0.95;                                                    // car glass
	} else if (k == 16) { col = base * (0.94 + 0.12 * nz.r); rough = 0.20; spec = 0.75; metal = 0.12; col = mix(col, vec3(0.20, 0.18, 0.15), 0.20 * smoothstep(0.75, 0.30, UV.y)); }   // car paint with road dirt along the sills
	else { col = base * (1.0 + (nz.r - 0.5) * 0.16) * mix(vec3(1.0), age, 0.6); emis = base * glow * g_night; }
	if (hu != 0.0 || hv != 0.0) { nw = normalize(nw - tu * hu - tv * hv); NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz); }
	emis += col * inst.a * g_night * vec3(1.0, 0.72, 0.42);
	float wet = g_wetness * up;
	col *= mix(1.0, 0.62, wet * (k == 3 || k == 9 ? 0.0 : 1.0));
	rough = mix(rough, min(rough, 0.18 + 0.2 * nz.b), wet);
	// snow lies on everything that looks up; warm skylights and lamps keep a hole in it, floors inside open buildings (plain, with their own glow) stay bare
	if (snow_cover > 0.0) {
		float hold = k == 9 ? 0.35 : (k == 5 ? 0.15 : (k == 0 && glow > 0.01 ? 0.0 : 1.0)); float patchy = nz.r * 0.45 + textureGrad(noise, wp.xz / 4.7, ex.xz / 4.7, ey.xz / 4.7).r * 0.35;
		float sn = smoothstep(0.0, 0.35, snow_cover * 1.35 * hold - patchy * (1.0 - snow_cover * 0.75)) * smoothstep(0.45, 0.80, up); float drift = textureGrad(noise, wp.xz / 13.0 + 0.37, ex.xz / 13.0, ey.xz / 13.0).r;
		col = mix(col, vec3(0.80, 0.84, 0.90) * (0.90 + 0.12 * drift), sn); rough = mix(rough, 0.92, sn); metal *= 1.0 - sn; spec = mix(spec, 0.25, sn); emis *= 1.0 - 0.9 * sn;
	}
	ALBEDO = col; ROUGHNESS = clamp(rough, 0.03, 1.0); METALLIC = metal; SPECULAR = spec; EMISSION = emis + murk(wp, CAMERA_POSITION_WORLD);
}
