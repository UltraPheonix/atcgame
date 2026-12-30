shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// City, suburbs, sheds, containers. COLOR = wall colour, INSTANCE_CUSTOM = seed, type, buried share of the height, lit share.
// type: 0 house 1 flats 2 ribbon-window office 3 curtain wall 4 shed 5 plain
#include "res://world/land_common.gdshaderinc"
#include "res://world/relief.gdshaderinc"
global uniform float g_night;
global uniform float g_wetness;
uniform float window_light = 1.0;   // evening .. small hours
global uniform float snow_cover;
uniform vec3 fill = vec3(0.0);          // light thrown back by the ground and the houses opposite: keeps shaded fronts from going black
varying vec3 lp; varying flat vec4 cu; varying flat vec3 wall; varying flat vec3 ln; varying flat vec3 sz;

float h21(vec2 p, float s) { uvec2 q = uvec2(uint(int(p.x) + 4096), uint(int(p.y) + 4096)) * uvec2(1597334673u, 3812015801u); uint n = (q.x ^ q.y ^ uint(int(s * 65535.0) * 7919)) * 1597334673u; n ^= n >> 15u; n *= 2246822519u; n ^= n >> 13u; return float(n & 0xffffffu) / 16777215.0; }

void vertex() {
	sz = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)); cu = INSTANCE_CUSTOM; wall = COLOR.rgb; ln = NORMAL;
	lp = VERTEX * sz; lp.y -= cu.z * sz.y; v_sun = cloud_shade(MODEL_MATRIX[3].xz);
}

void fragment() {
	float seed = cu.x; int type = int(cu.y + 0.5); vec3 col = pow(wall, vec3(2.2));
	if (type >= 1 && type <= 3) { float k = fract(seed * 13.7); vec3 clad = k < 0.25 ? vec3(0.200, 0.110, 0.075) : (k < 0.45 ? vec3(0.300, 0.265, 0.215) : (k < 0.65 ? vec3(0.095, 0.098, 0.105) : (k < 0.82 ? vec3(0.215, 0.225, 0.230) : vec3(0.330, 0.320, 0.300)))); col = mix(col * 0.62, clad, 0.62); } float rough = 0.85; float spec = 0.35; float metal = 0.0; vec3 em = vec3(0.0);
	bool roof = ln.y > 0.3; float glassy = 0.0; float H = sz.y * (1.0 - cu.z); float px = max(length(dFdx(lp)), length(dFdy(lp)));
	if (roof) {
		if (type == 0) { float r = fract(seed * 7.3); col = r < 0.4 ? vec3(0.145, 0.045, 0.028) : (r < 0.7 ? vec3(0.060, 0.057, 0.058) : vec3(0.105, 0.060, 0.042)); col *= 0.85 + 0.3 * h21(floor(lp.xz * vec2(3.0, 1.0)), seed) * step(px, 0.3); }
		else if (type == 4) col = mix(vec3(0.30, 0.31, 0.32), col, 0.4) * (0.9 + 0.1 * step(0.5, fract(lp.x / 6.0)));
		else if (type != 5) { col = mix(vec3(0.16, 0.16, 0.16), vec3(0.34, 0.33, 0.31), fract(seed * 3.1)); vec2 q = floor(lp.xz / 7.0); col *= h21(q, seed) > 0.86 ? 1.7 : 1.0; }
	} else {
		float u = abs(ln.x) > 0.5 ? lp.z : lp.x; float face = abs(ln.x) > 0.5 ? (ln.x > 0.0 ? 1.0 : 2.0) : (ln.z > 0.0 ? 3.0 : 4.0); float v = lp.y;
		vec2 cell = vec2(3.1, 3.2); vec2 wsz = vec2(0.42, 0.48); if (type == 1) { float k = fract(seed * 5.3); cell = k < 0.4 ? vec2(3.1, 3.2) : (k < 0.7 ? vec2(4.2, 3.1) : vec2(2.4, 3.3)); wsz = k < 0.4 ? vec2(0.42, 0.48) : (k < 0.7 ? vec2(0.62, 0.62) : vec2(0.50, 0.70)); }
		if (type == 0) { cell = vec2(3.0, 2.8); wsz = vec2(0.36, 0.42); } else if (type == 2) { cell = vec2(1.6, 3.6); wsz = vec2(1.0, 0.52); } else if (type == 3) { cell = vec2(1.5, 3.7); wsz = vec2(0.93, 0.80); } else if (type == 4) { cell = vec2(9.0, 6.0); wsz = vec2(0.22, 0.16); }
		if (type != 5) {
			vec2 g = vec2(u, v) / cell; vec2 id = floor(g); vec2 f = fract(g) - vec2(0.5, 0.54); vec2 aa = max(fwidth(g), vec2(1e-4));
			vec2 e = clamp((wsz * 0.5 - abs(f)) / aa + 0.5, vec2(0.0), vec2(1.0)); float win = mix(e.x * e.y, wsz.x * wsz.y, clamp(max(aa.x, aa.y) * 1.6 - 0.6, 0.0, 1.0)); win *= step(0.0, v) * step(v, H - 0.6);
			if (type == 0) win *= step(v, 5.6);
			vec3 glass = type == 3 ? vec3(0.028, 0.040, 0.050) : vec3(0.022, 0.026, 0.030); col *= 0.92 + 0.10 * h21(vec2(id.y, face), seed); glassy = win; vec3 mirror = mix(vec3(0.12, 0.155, 0.185), vec3(0.24, 0.275, 0.285), fract(seed * 9.1)); if (type == 2 || type == 3) glass = mix(glass, mirror, 0.65); col = mix(col, glass, win); rough = mix(rough, 0.12, win); spec = mix(spec, type == 3 ? 0.95 : 0.6, win);
			if (g_night > 0.01) {
				// groups of windows keep one state as they shrink below a pixel, so the city glitters without crawling
				float lod = max(0.0, ceil(log2(max(px / cell.y * 1.1, 1e-3)))); vec2 gid = floor(id / exp2(lod)); float on = step(h21(gid + face * 131.0, seed + 0.01 * lod), cu.w * window_light * (type == 2 || type == 3 ? 0.55 : 0.75)); float tone = h21(gid + 17.0 + face * 57.0, seed);
				vec3 lc = tone < 0.62 ? vec3(1.0, 0.63, 0.30) : (tone < 0.9 ? vec3(1.0, 0.82, 0.58) : vec3(0.72, 0.86, 1.0)); em = lc * on * win * g_night * (0.35 + 0.9 * h21(gid + 71.0, seed)) * mix(1.0, 1.5, clamp(lod, 0.0, 1.0));
			}
		}
		if (type == 4) { // distribution sheds: a painted band under the eaves, dock doors with rubber shelters, a plinth
			float c = u / 7.0; float ci = floor(c); float cf = abs(fract(c) - 0.5) * 7.0; float has = step(0.30, h21(vec2(ci, face), seed)) * step(18.0, abs(ln.x) > 0.5 ? sz.z : sz.x); float ap = max(fwidth(u), fwidth(v)) + 1e-3;
			vec3 brand = fract(seed * 5.7) < 0.3 ? vec3(0.035, 0.10, 0.24) : (fract(seed * 5.7) < 0.55 ? vec3(0.30, 0.045, 0.03) : (fract(seed * 5.7) < 0.75 ? vec3(0.03, 0.16, 0.09) : vec3(0.10, 0.105, 0.11)));
			col = mix(col, brand, clamp((v - (H - 2.0)) / ap, 0.0, 1.0) * 0.9); col = mix(col, vec3(0.16), clamp((0.9 - v) / ap, 0.0, 1.0));
			float fr = clamp((1.9 - cf) / ap + 0.5, 0.0, 1.0) * clamp((4.3 - v) / ap + 0.5, 0.0, 1.0) * has; float dr = clamp((1.4 - cf) / ap + 0.5, 0.0, 1.0) * clamp((3.7 - v) / ap + 0.5, 0.0, 1.0) * has;
			col = mix(col, vec3(0.03), fr); col = mix(col, h21(vec2(ci, face + 9.0), seed) > 0.8 ? vec3(0.025) : vec3(0.42, 0.43, 0.43), dr);
		}
		if (type >= 1 && type <= 3) {   // floor edges, piers, a core without windows, a glazed ground floor, a dark cornice: what tells a building from a box
			float ap = max(fwidth(u), fwidth(v)) + 1e-3; float wide = abs(ln.x) > 0.5 ? sz.z : sz.x; float fine = 1.0 - smoothstep(0.35, 1.2, ap);
			float fl = abs(fract(v / cell.y) - 0.5) * cell.y; float slab = clamp((fl - cell.y * 0.5 + 0.16) / ap + 0.5, 0.0, 1.0); if (type != 3) col *= 1.0 - 0.38 * slab * fine;
			if (type == 2) { float pier = clamp((0.20 - abs(fract(u / 6.4) - 0.5) * 6.4) / ap + 0.5, 0.0, 1.0); vec3 pc = pow(wall, vec3(2.2)) * 0.45; col = mix(col, pc, pier * step(0.35, fract(seed * 3.3))); glassy *= 1.0 - pier * step(0.35, fract(seed * 3.3)); }
			float core = clamp((2.1 - abs(u - wide * (fract(seed * 7.7) - 0.5) * 0.6)) / ap + 0.5, 0.0, 1.0) * step(28.0, wide); vec3 cc = mix(vec3(0.12, 0.125, 0.13), vec3(0.24, 0.12, 0.08), step(0.6, fract(seed * 11.1))); col = mix(col, cc, core); glassy *= 1.0 - core; em *= 1.0 - core;
			float base = clamp((4.4 - v) / ap + 0.5, 0.0, 1.0); float bay = clamp((abs(fract(u / 5.0) - 0.5) * 5.0 - 2.25) / ap + 0.5, 0.0, 1.0); col = mix(col, mix(vec3(0.018, 0.022, 0.026), vec3(0.11), bay), base); rough = mix(rough, 0.15, base * (1.0 - bay)); em = mix(em, vec3(1.0, 0.74, 0.44) * g_night * 0.55 * (1.0 - bay) * window_light, base);
			col = mix(col, vec3(0.055), clamp((v - H + 0.9) / ap + 0.5, 0.0, 1.0));
			float drip = texture(cloud_map, vec2(u / 90.0 + seed, v / 700.0)).r; col *= 1.0 - 0.10 * drip;
		}
		if (type == 2 || type == 3) metal = (type == 3 ? 0.62 : 0.42) * glassy;
		if (type == 4 || type == 5) col *= 0.93 + 0.07 * step(0.5, fract(u / 1.1)) * step(px, 0.4);
		col *= 0.70 + 0.30 * smoothstep(0.0, 9.0, v);
		if (type == 1 || type == 2) col *= 1.0 + 0.12 * g_night;
		em += pow(wall, vec3(2.2)) * vec3(1.0, 0.66, 0.36) * g_night * 0.055 * smoothstep(16.0, 0.0, v);   // street light on the lower walls
	}
	// depth: ribs on sheds, seams and tiles on roofs, windows set back, panes that hang unevenly, streaks from every edge
	vec3 wax = MODEL_MATRIX[0].xyz / sz.x, way = vec3(0.0, 1.0, 0.0), waz = MODEL_MATRIX[2].xyz / sz.z; vec3 wnn = normalize((MODEL_MATRIX * vec4(ln / (sz * sz), 0.0)).xyz); vec2 sl = vec2(0.0); vec3 tu = abs(ln.x) > 0.5 ? waz : wax; float u0 = abs(ln.x) > 0.5 ? lp.z : lp.x;
	if (roof) { if (type == 4 || type == 5) sl.x = 1.4 * rl_joint(u0, 0.5, 0.05, px); else if (type == 0) sl.x = 0.8 * sin(u0 * 28.0) * rl_fade(0.22, px); rough += 0.12 * (h21(floor(lp.xz / 3.0), seed) - 0.5); }
	else {
		if (type == 4 || type == 5) { sl.x = rl_ribs(u0, 0.27, 0.8, px); sl += rl_sheet(floor(vec2(u0, lp.y) / vec2(1.08, 5.0)) + seed * 90.0, fract(vec2(u0, lp.y) / vec2(1.08, 5.0)), 0.012, px / 1.08); }
		else { vec2 pc = vec2(u0 / 1.55, lp.y / 3.3); sl = rl_sheet(floor(pc) + seed * 70.0, fract(pc), 0.016, px / 1.55) * glassy; }
		col *= 1.0 - 0.20 * rl_streak(u0 * 0.7, max(H - lp.y, 0.0), 0.5 * H, seed) * (1.0 - glassy) * rl_fade(1.2, px) - 0.24 * rl_foot(lp.y, u0) * rl_fade(1.5, px);
	}
	if (sl != vec2(0.0)) NORMAL = normalize((VIEW_MATRIX * vec4(rl_bend(wnn, tu, roof ? waz : way, sl), 0.0)).xyz);
	if (roof) col = mix(col, vec3(0.80, 0.84, 0.90), snow_cover * 0.9);
	float wet = g_wetness; col *= 1.0 - 0.22 * wet; if (roof) rough = mix(rough, 0.35, wet);
	ALBEDO = col; METALLIC = metal; ROUGHNESS = rough; SPECULAR = spec; EMISSION = em + col * (1.0 - metal) * fill * (roof ? 0.0 : 0.6);
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0); vec3 L = LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0); DIFFUSE_LIGHT += nl * L / PI;
	vec3 H = normalize(LIGHT + VIEW); float a = max(ROUGHNESS * ROUGHNESS, 0.02); float a2 = a * a; float nh = clamp(dot(NORMAL, H), 0.0, 1.0); float q = nh * nh * (a2 - 1.0) + 1.0;
	SPECULAR_LIGHT += min(a2 / (PI * q * q), 40.0) * 0.25 * (0.04 + 0.96 * pow(1.0 - clamp(dot(LIGHT, H), 0.0, 1.0), 5.0)) * nl * L / PI * SPECULAR_AMOUNT;
}
