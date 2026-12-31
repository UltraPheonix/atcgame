shader_type spatial;
// The state of a runway, laid over the painted asphalt: damp film, puddles with rings, snow, wheel tracks, slush, ice, de-icing fluid, rubber.
// `prof` holds the state along the runway (256 cells, two rows): water, snow, slush, ice in mm / fluid, rubber, ploughed-away snow in mm, wheel tracks.
// A team at work gives a sharp edge: behind it the shader multiplies by what the team leaves over, long before the texture is rewritten.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley;
global uniform float g_night;
global uniform float g_wetness;
global uniform vec2 g_wind; global uniform vec3 g_blown;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D prof : filter_linear, repeat_disable;
uniform vec3 rwy = vec3(-1700.0, 1700.0, -400.0); // west end, east end, z
uniform float cells = 256.0;
uniform float edge[5];            // how far each of the five lanes is done, from the north
uniform vec2 work = vec2(0.0);    // kind (0 nobody, 1 plough or brush, 2 sprayer, 3 rubber), x up to which `prof` already knows about it
uniform vec4 after_a = vec4(1.0);
uniform vec2 after_b = vec2(0.0, 1.0); // fluid added, share of rubber left
uniform float rain = 0.0;
uniform float t = 0.0;
uniform float dry_snow = 0.0;     // loose snow for the wind
uniform vec3 sky_low = vec3(0.5);
uniform vec3 sky_high = vec3(0.3, 0.4, 0.6);
uniform float lamps = 0.0;        // brightness of the edge lights
uniform int quality = 2;
varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; NORMAL = vec3(0.0, 1.0, 0.0); }

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float bell(float x) { return exp(-x * x); }
// rings of falling drops: slope of the surface
vec2 rings(vec2 p, float time) {
	vec2 g = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (i == 0 ? 1.7 : 2.6) + float(i) * 7.3; vec2 c = floor(q); float h = hash(c + float(i) * 31.0); float age = fract(time * (0.9 + 0.5 * h) + h * 17.0);
		vec2 o = vec2(hash(c + 3.1), hash(c + 5.7)) * 0.5 + 0.25; vec2 d = fract(q) - o; float r = length(d); float w = age * 0.42;
		g += d / max(r, 0.01) * sin((r - w) * 60.0) * smoothstep(0.07, 0.0, abs(r - w)) * (1.0 - age) * step(h, 0.35 + rain * 0.65);
	}
	return g;
}
// markings: snow lies on them first, water leaves them readable
float paint(float x, float az) {
	float d = min(x - rwy.x, rwy.y - x); float m = step(abs(az - 22.0), 0.5);
	m = max(m, step(6.0, d) * step(d, 51.7) * step(1.6, az) * step(az, 21.4) * 0.55);
	m = max(m, step(311.0, d) * step(d, 357.0) * step(11.0, az) * step(az, 20.1));
	return max(m, step(az, 0.45) * step(fract((x - rwy.x - 118.0) / 61.0), 0.6) * step(118.0, d));
}
void lay(inout vec4 s, vec3 c, float a) { s = vec4(s.rgb * (1.0 - a) + c * a, s.a * (1.0 - a) + a); }

void fragment() {
	vec2 p = wp.xz; float x = p.x, z = p.y - rwy.z, az = abs(z), len = rwy.y - rwy.x;
	vec2 dx = dFdx(p), dy = dFdy(p); float px = max(max(length(vec2(dx.x, dy.x)), length(vec2(dx.y, dy.y))), 1e-4);
	vec4 far = texture(noise, p / 911.0), mid = texture(noise, p.yx / 173.0 + 0.31), near = texture(noise, p / 23.7), fine = texture(noise, p / 3.1);
	// ---- what lies here
	float u = (x - rwy.x) / len, h = 0.51 / cells, cu = (work.y - rwy.x) / len; float e = -1e6; float ragged = (near.r - 0.5) * 2.4 + (fine.r - 0.5) * 1.6;
	if (work.x > 0.5) { u = x < work.y ? min(u, cu - h) : max(u, cu + h); e = edge[clamp(int((z + 18.0) / 7.2), 0, 4)] + ragged * (work.x > 1.5 ? 0.35 : 1.0); }
	vec4 a = textureLod(prof, vec2(u, 0.25), 0.0), b = textureLod(prof, vec2(u, 0.75), 0.0);
	float width = work.x > 1.5 ? 17.4 : 18.0; float strip = smoothstep(-0.5, 0.5, az - 18.0 + (near.r - 0.5) * 0.9);
	if (work.x > 0.5 && x >= work.y && x < e && az < width + 0.4) { b.z += a.y * (1.0 - after_a.y); a *= after_a; b.x = min(1.0, b.x + after_b.x); b.y *= after_b.y; }
	float left = b.z * strip; a.y = max(a.y, left);                              // the outermost metres are never ploughed quite clean
	float low = far.g * 0.35 + mid.g * 0.4 + near.r * 0.35; float pool = low * 0.72 + near.r * 0.22 + fine.b * 0.06; // the same hollows as in the pavement
	float n = 0.42 * mid.r + 0.33 * near.r + 0.25 * fine.r; float rubz = 0.0; float ends = min(x - rwy.x, rwy.y - x);
	rubz = smoothstep(90.0, 330.0, ends) * (1.0 - smoothstep(430.0, 1050.0, ends)); float band = bell((az - 3.9) / 2.6) + 0.42 * bell(z / 8.5);
	vec4 s = vec4(0.0); float rough = 0.95, gloss = 0.0, spec = 0.25; vec3 nw = vec3(0.0, 1.0, 0.0);
	// ---- rubber: more of it than the asphalt was drawn with, or scrubbed off
	float streak = texture(noise, vec2(x / 260.0, z / 3.3)).r * 0.65 + texture(noise, vec2(x / 61.0, z / 1.4 + 0.4)).r * 0.45;
	float more = smoothstep(0.42, 1.0, b.y), less = smoothstep(0.17, 0.04, b.y);
	lay(s, vec3(0.018, 0.018, 0.020), clamp(more * rubz * band * smoothstep(0.05, 0.8, streak) * 1.1, 0.0, 0.85)); lay(s, vec3(0.120, 0.119, 0.116) * (0.85 + 0.3 * fine.r), less * rubz * clamp(band * 1.5, 0.0, 1.0) * 0.72);
	// ---- fluid: a dark, faintly green film with the pattern of the nozzles
	float jets = 0.75 + 0.25 * cos(z * 6.2832) * (1.0 - smoothstep(0.15, 0.5, px)); float fl = b.x * smoothstep(17.6, 16.8, az) * jets; float flow = smoothstep(0.15, 0.6, b.x * (0.7 + 0.6 * near.r)) * smoothstep(17.8, 16.6, az);
	lay(s, vec3(0.012, 0.020, 0.013), flow * 0.42); rough = mix(rough, 0.13, flow); gloss = max(gloss, 0.62 * flow * jets);
	// ---- water
	float dryp = 0.30 * mid.r + 0.25 * near.r; float film = smoothstep(dryp * 0.55, dryp * 0.55 + 0.16, a.x) * (1.0 - 0.75 * paint(x, az)); float own = 1.0 - 0.85 * g_wetness;
	float T = mix(0.86, 0.36, smoothstep(0.35, 10.0, a.x)) - 0.09 * smoothstep(9.0, 22.0, az); float pud = smoothstep(T - 0.02, T + 0.035, pool) * smoothstep(0.25, 0.8, a.x); pud = mix(pud, smoothstep(T - 0.10, T + 0.12, pool) * smoothstep(0.25, 0.8, a.x), smoothstep(0.4, 2.0, px));
	lay(s, vec3(0.006, 0.007, 0.008), clamp(film * 0.40 * own + pud * 0.45, 0.0, 0.8)); rough = mix(rough, 0.26 + 0.12 * fine.b, film); rough = mix(rough, 0.035, pud); gloss = max(gloss, max(film * 0.40 * own, pud)); spec = mix(spec, 0.5, max(film, max(pud, flow)));
	if (quality > 0 && pud > 0.01 && rain > 0.02 && px < 0.14) { vec2 g = rings(p, t) * (1.0 - smoothstep(0.05, 0.14, px)); nw.xz += g * 0.22 * pud; }
	nw.xz += (texture(noise, p / 11.0 + g_blown.xy * 0.012).rb - 0.5) * 0.012 * pud * clamp(length(g_wind) * 0.25, 0.2, 1.6);
	// ---- wheel tracks: three lines per aircraft, wandering a little
	float w1 = (texture(noise, vec2(x / 900.0, 0.21)).r - 0.5) * 5.0, w2 = (texture(noise, vec2(x / 700.0, 0.67)).r - 0.5) * 8.0;
	float tr = bell((abs(z - w1) - 3.8) / 0.75) + 0.8 * bell((abs(z - w2) - 5.2) / 0.9) + 0.6 * bell((z - w1) / 0.45) + 0.45 * bell((z - w2) / 0.45); tr = clamp(tr, 0.0, 1.0) * clamp(b.w, 0.0, 1.0);
	// ---- ice, glassy with white frost in the cracks
	float ice = smoothstep(0.06, 0.45, a.w - n * 0.18); lay(s, mix(vec3(0.20, 0.25, 0.29), vec3(0.55, 0.60, 0.65), smoothstep(0.45, 0.95, near.r * 0.6 + fine.g * 0.4)), ice * (0.34 + 0.30 * smoothstep(0.3, 0.9, mid.r))); lay(s, vec3(0.74, 0.78, 0.82), ice * smoothstep(0.02, 0.25, near.a) * 0.45);
	rough = mix(rough, 0.055 + 0.16 * smoothstep(0.55, 0.9, near.r), ice); gloss = mix(gloss, 0.85, ice); spec = mix(spec, 0.5, ice);
	// ---- slush: grey, wet, cut by every wheel
	float sl = smoothstep(n - 0.14, n + 0.20, a.z / 2.2 * (1.0 - 0.75 * tr) + 0.10 * paint(x, az) * step(0.05, a.z)); lay(s, mix(vec3(0.20, 0.20, 0.20), vec3(0.44, 0.45, 0.46), smoothstep(0.25, 0.85, near.g * 0.5 + fine.r * 0.5)), sl * 0.90);
	rough = mix(rough, 0.20 + 0.35 * fine.r, sl); gloss = mix(gloss, 0.30 * smoothstep(0.6, 0.25, fine.r), sl);
	// ---- snow
	vec2 wd = length(g_wind) > 0.3 ? normalize(g_wind) : vec2(1.0, 0.0); vec2 q = vec2(dot(p, wd), dot(p, vec2(-wd.y, wd.x))); float blown = texture(noise, vec2(q.x / 110.0, q.y / 9.0)).r;
	float k = a.y / 3.0 * (1.0 + 0.25 * bell((az - 20.0) / 4.0)) + 0.16 * paint(x, az) * smoothstep(0.02, 0.4, a.y) - 0.10 * bell(z / 7.0); float cov = smoothstep(mix(n, blown, 0.45) - 0.10, mix(n, blown, 0.45) + 0.16, k); cov *= smoothstep(0.03, 0.12, a.y);
	cov *= 1.0 - 0.92 * tr * (1.0 - smoothstep(9.0, 26.0, a.y) * 0.5); vec3 white = vec3(0.80, 0.84, 0.89) * (0.86 + 0.20 * near.r + 0.10 * (fine.r - 0.5));
	lay(s, white, cov * 0.97); rough = mix(rough, 0.88, cov); gloss *= 1.0 - cov; spec = mix(spec, 0.3, cov);
	float bk = 1.0 - smoothstep(0.02, 0.10, px); vec2 slope = vec2(texture(noise, (p + vec2(0.06, 0.0)) / 3.1).r - fine.r, texture(noise, (p + vec2(0.0, 0.06)) / 3.1).r - fine.r) * bk; nw.xz -= slope * 1.6 * max(cov, sl * 0.7);
	// snow snakes: loose snow running with the wind, over cleared asphalt too
	if (dry_snow > 0.01) { float v = length(g_wind); float s1 = texture(noise, vec2((q.x - g_blown.z * 1.15) / 150.0, q.y / 11.0)).r * texture(noise, vec2((q.x - g_blown.z * 0.85) / 57.0, q.y / 4.5 + 0.3)).r; float sn = smoothstep(0.24, 0.62, s1) * smoothstep(3.0, 9.0, v) * dry_snow * 0.42; lay(s, vec3(0.80, 0.84, 0.89), sn); rough = mix(rough, 0.9, sn); gloss *= 1.0 - sn; }
	// ---- light mirrored in what is wet, on top of what the renderer finds: sky and edge lamps
	vec3 v = normalize(wp - CAMERA_POSITION_WORLD); vec3 r = reflect(v, normalize(nw)); r.y = abs(r.y); float fres = 0.02 + 0.98 * pow(clamp(1.0 - r.y, 0.0, 1.0), 5.0); vec3 em = mix(sky_low, sky_high, sqrt(clamp(r.y, 0.0, 1.0))) * fres * gloss * (1.0 - 0.5 * rough);
	if (lamps > 0.001 && gloss > 0.02) for (int i = 0; i < 2; i++) {
		float zl = rwy.z + (i == 0 ? -24.3 : 24.3); float f = (zl - wp.z) / (abs(r.z) < 1e-4 ? 1e-4 : r.z); if (f <= 0.0) continue; vec3 q2 = wp + r * f; float gx = mod(q2.x - rwy.x + 30.0, 60.0) - 30.0;
		float sx = 0.22 + f * (0.0016 + rough * 0.035) + f * px * 0.0006, sy = 0.30 + f * (0.004 + rough * 0.42); bool amber = min(q2.x - rwy.x, rwy.y - q2.x) < 600.0;
		em += (amber && false ? vec3(1.0, 0.55, 0.12) : vec3(1.0, 0.82, 0.56)) * lamps * bell(gx / sx) * bell((q2.y - 0.38) / sy) * gloss * (0.22 / (0.22 + rough * 3.0)) * 2.4;
	}
	float A = max(s.a, clamp(gloss, 0.0, 1.0) * 0.12); if (A < 0.004) discard;
	ALBEDO = s.rgb / max(s.a, 0.001); ALPHA = clamp(A, 0.0, 1.0); EMISSION = min(em * (1.0 - A * 0.6) / A, vec3(24.0)); ROUGHNESS = rough; SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
}
