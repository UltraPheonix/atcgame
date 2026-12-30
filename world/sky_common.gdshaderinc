// Sky for Halden Bay: single-scattering atmosphere + ozone, raymarched low clouds, high cirrus, sun, moon, stars, city glow, lightning.
// Included by sky_half.gdshader / sky_quarter.gdshader, which only choose the resolution of the expensive pass (LOW_PASS / LOW_COLOR).
// All motion comes from uniforms (no TIME), so the reflection cubemap refreshes at a rate world.gd controls.

uniform vec3 sun_dir = vec3(0.3, 0.5, 0.6);
uniform vec3 moon_dir = vec3(-0.3, 0.5, 0.6);
uniform float sun_gain = 20.0;          // radiance scale for sunlight scattering
uniform float moon_gain = 0.0;
uniform vec3 sun_disc = vec3(30.0);     // colour of the disc after the air
uniform vec3 cloud_sun = vec3(2.0);     // light reaching the clouds (sun or moon)
uniform vec3 cloud_dir = vec3(0.3, 0.5, 0.6);
uniform vec3 amb_top = vec3(0.3, 0.4, 0.6);
uniform vec3 amb_bottom = vec3(0.2);
uniform vec3 haze_away = vec3(0.6);
uniform vec3 ground_color = vec3(0.1);
uniform vec3 night_glow = vec3(0.0);    // airglow
#include "res://world/murk.gdshaderinc"
uniform vec4 deck_glow = vec4(0.0);       // low cloud at night: light the apron throws up onto it (rgb), and the town's share (w)
uniform vec3 city_glow = vec3(0.0);
uniform float turbidity = 1.0;
uniform float cover = 0.4;
uniform float stratus = 0.0;            // 0 separate cumulus .. 1 closed deck
uniform float cloud_base = 1200.0;
uniform float cloud_top = 2400.0;
uniform float cloud_density = 1.0;
uniform float storm = 0.0;
uniform float cirrus = 0.4;
uniform float alto = 0.0;
uniform float fog_beta = 0.00005;       // extinction near the ground, 1/m
uniform float fog_top = 600.0;          // depth of the hazy layer, m
uniform vec2 cloud_offset = vec2(0.0);
uniform vec2 cirrus_offset = vec2(0.0);
uniform float cloud_time = 0.0;
uniform float star_vis = 0.0;
uniform mat3 celestial = mat3(1.0);
uniform vec4 flash = vec4(0.0, 0.0, 1.0, 0.0);
uniform int steps = 40;
uniform sampler2D cloud_map : repeat_enable, filter_linear;
uniform sampler2D cumulus_map : repeat_enable, filter_linear_mipmap;
uniform sampler3D cloud_vol : repeat_enable, filter_linear;
uniform sampler2D moon_tex : repeat_disable, filter_linear;

const float RE = 6371000.0;
const float MAP_SIZE = 26000.0;
const vec3 B_RAY = vec3(5.802e-6, 13.558e-6, 33.1e-6);
const vec3 B_OZO = vec3(0.650e-6, 1.881e-6, 0.085e-6);
const float B_MIE = 3.996e-6;

float chapman(float X, float h, float cz) {
	float c = sqrt(X + h);
	if (cz >= 0.0) return c / (c * cz + 1.0) * exp(-h);
	float x0 = sqrt(max(0.0, 1.0 - cz * cz)) * (X + h);
	return min(2.0 * sqrt(x0) * exp(min(X - x0, 40.0)) - c / (1.0 - c * cz) * exp(-h), 1e6);
}
vec3 tau_light(float h, float cz) {
	float r = RE + h;
	float tr = 8000.0 * chapman(RE / 8000.0, h / 8000.0, cz);
	float tm = 1200.0 * chapman(RE / 1200.0, h / 1200.0, cz);
	float s = r / (RE + 25000.0);
	float oz = 15000.0 / sqrt(max(0.02, 1.0 - s * s * (1.0 - cz * cz))) * smoothstep(40000.0, 10000.0, h);
	return B_RAY * tr + vec3(B_MIE * 1.11 * turbidity * tm) + B_OZO * oz;
}
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (12.566 * pow(max(1e-4, 1.0 + g2 - 2.0 * g * c), 1.5)); }

vec3 atmosphere(vec3 rd, vec3 ld, int n) {
	rd.y = max(rd.y, 0.0005); rd = normalize(rd);
	float r0 = RE + 60.0;
	float b = r0 * rd.y; float tmax = -b + sqrt(b * b + (RE + 90000.0) * (RE + 90000.0) - r0 * r0);
	float mu = dot(rd, ld);
	float pr = 0.0596831 * (1.0 + mu * mu); float pm = hg(mu, 0.78);
	vec3 L = vec3(0.0); vec3 tv = vec3(0.0); float t0 = 0.0;
	for (int i = 0; i < n; i++) {
		float f = (float(i) + 1.0) / float(n); float t1 = tmax * f * f * f; float dt = t1 - t0; float t = (t0 + t1) * 0.5; t0 = t1;
		float r = sqrt(r0 * r0 + t * t + 2.0 * r0 * t * rd.y); float h = r - RE;
		float dr = exp(-h / 8000.0); float dm = exp(-h / 1200.0) * turbidity;
		float cz = (r0 * ld.y + t * mu) / r;
		vec3 tl = tau_light(h, cz);
		vec3 ext = B_RAY * dr + vec3(B_MIE * 1.11 * dm) + B_OZO * max(0.0, 1.0 - abs(h - 25000.0) / 15000.0);
		vec3 dtau = ext * dt; vec3 T = exp(-tv - dtau * 0.5);
		vec3 sr = B_RAY * dr; vec3 sm = vec3(B_MIE * dm);
		// light scattered more than once is roughly isotropic and survives longer paths
		vec3 ms = (sr + sm) * exp(-tl * 0.08) * vec3(0.022, 0.026, 0.034) * smoothstep(-0.12, 0.12, cz);
		L += T * dt * ((sr * pr + sm * pm) * exp(-tl) + ms);
		tv += dtau;
	}
	return L;
}

float remap01(float v, float a, float b) { return clamp((v - a) / (b - a), 0.0, 1.0); }

float shell(vec3 rd, float alt) { // distance to a spherical shell above the viewer
	float b = RE * rd.y; return -b + sqrt(b * b + 2.0 * RE * alt + alt * alt);
}

// Local cloud amount (0..1) from the drifting weather map: 0 at the rim of a cloud, 1 in the middle of a big one
float local_cover(vec2 xz) {
	vec4 m = textureLod(cloud_map, (xz + cloud_offset) / MAP_SIZE, 2.2);      // smooth cells: the volume noise adds the small shapes
	float th = 1.0 - cover;
	float cu = remap01(m.r, th - 0.05, th + 0.34);
	float st = clamp(cover * 1.25 - 0.18 + (m.g - 0.5) * 0.75 + (m.r - 0.5) * 0.35, 0.0, 1.0);
	return mix(cu, st, stratus);
}

// Cumulus: heaps of round billows on a flat base, drawn by tools/make_world_tex.py as two height fields (large and small clouds).
// A cloud is born when the cover reaches its rank and then swells to full size. Returns the height of its top in m above the base.
float cumulus_top(vec2 q, float thick, float lod) {
	vec4 m = textureLod(cumulus_map, q / MAP_SIZE, lod); vec2 g = smoothstep(vec2(0.0), vec2(0.16), vec2(cover * 1.95) - m.ga);
	return max(m.r * 1.36 * g.x, m.b * 0.50 * g.y) * thick;
}
// Depth in m below the surface of the cloud (negative outside). The noise bends the billows sideways, so they bulge and overhang.
float cumulus_s(vec3 q, float y, float thick, float lod, float fine) {
	vec3 w = textureLod(cloud_vol, q / 1500.0, 0.0).rgb - 0.5; vec2 off = w.rg * 210.0; float up = smoothstep(0.0, 160.0, y);
	if (fine > 0.01) { vec3 e = textureLod(cloud_vol, q / 520.0 + vec3(0.0, cloud_time * 0.004, 0.0), 0.0).rgb - 0.5; off += e.gb * 120.0 * fine; w.b += e.g * 0.55 * fine; }
	float s = cumulus_top(q.xz + off, thick, lod) - y - 26.0;
	s -= (0.5 - w.r) * 90.0;                                                  // hollows between the billows
	if (fine > 0.35 && s > -40.0 && s < 260.0) {
		vec3 d = textureLod(cloud_vol, q / 178.0 - vec3(cloud_time * 0.003, 0.0, 0.0), 0.0).rgb;
		s -= mix(d.b * 95.0, (1.0 - d.g) * 62.0, up) * fine;                 // cauliflower above, torn wisps underneath
	}
	return s;
}
float cumulus_d(vec3 q, float h, float thick, float lod, float fine) {
	float y = h * thick; float s = cumulus_s(q, y, thick, lod, fine); if (s <= 0.0) return 0.0;
	float n = textureLod(cloud_vol, q / 900.0, 0.0).b;
	return clamp(s / mix(150.0, 85.0, smoothstep(0.0, 260.0, y)), 0.0, 1.0) * smoothstep(0.0, 70.0, y - n * 70.0 + 22.0);
}

float stratus_d(vec3 q, float h, float lc, float fine) {
	float prof = smoothstep(0.0, 0.05, h) * smoothstep(1.0, 0.75, h);
	float n = textureLod(cloud_vol, q / 3400.0, 0.0).r;
	float d = remap01(mix(n, n * 0.55 + 0.45, 0.6) * prof, 1.0 - lc * 0.92, 1.0);
	if (fine > 0.01 && d > 0.0) { float e = 1.0 - textureLod(cloud_vol, q / 820.0, 0.0).g; d = remap01(d, e * 0.22 * (1.0 - d * 0.6) * fine, 1.0); }
	return d * smoothstep(0.0, 0.42, d);
}

float cloud_d(vec3 p, float h, float thick, float lod, float fine) {
	vec3 q = vec3(p.x + cloud_offset.x, p.y, p.z + cloud_offset.y); float d = 0.0;
	if (stratus < 0.98) d += (1.0 - stratus) * cumulus_d(q, h, thick, lod, fine);
	if (stratus > 0.02) { q.y *= 1.1; d += stratus * stratus_d(q, h, local_cover(p.xz), fine); }
	return d;
}

// Returns premultiplied radiance and transmittance (a). Steps grow with the distance, so near and far clouds get the same detail on the screen.
vec4 clouds(vec3 rd, float dither, int n, int nl) {
	if (rd.y < 0.004 || cover < 0.02) return vec4(0.0, 0.0, 0.0, 1.0);
	float t0 = shell(rd, cloud_base); float t1 = shell(rd, cloud_top);
	float maxd = 52000.0;
	if (t0 > maxd) return vec4(0.0, 0.0, 0.0, 1.0);
	t1 = min(t1, min(maxd, t0 + mix(60000.0, 7000.0, stratus)));
	float mu = dot(rd, cloud_dir);
	float ph = min(mix(hg(mu, 0.72), hg(mu, -0.18), 0.50) * 12.566, 2.8);
	float ph_edge = min(hg(mu, 0.90) * 1.5, 6.0);                // silver lining
	float grow = mix(1.05, 0.55, stratus) / float(n); float thick = cloud_top - cloud_base;
	float t = t0 * (1.0 + grow * 0.25 * dither); vec3 C = vec3(0.0); float T = 1.0; float depth = 0.0; float dw = 0.0;
	float sig = 0.030 * cloud_density; int fine = 0;
	for (int i = 0; i < n * 3; i++) {
		if (t > t1) break;
		float dt = clamp(t * grow, 55.0, 700.0); float lod = clamp(log2(t / 14000.0), 0.0, 2.5);
		vec3 p = rd * t; float alt = p.y + dot(p.xz, p.xz) / (2.0 * RE); float h = (alt - cloud_base) / thick; vec3 lp = vec3(p.x, alt, p.z);
		bool hit = h >= 0.0 && h <= 1.0 && cloud_d(lp, h, thick, lod, 0.0) > 0.0;
		// stride through clear air, then step back and go in small steps once inside
		if (fine == 0) { if (hit) { fine = 5; t -= dt * (0.70 + 0.25 * dither); } else t += dt; continue; }
		float st = dt * 0.24;
		if (!hit) { fine--; t += st; continue; }
		fine = 5;
		float d = cloud_d(lp, h, thick, lod, 1.0 - 0.70 * smoothstep(12000.0, 36000.0, t));
		if (d > 0.004) {
			float od = 0.0; float ls = 55.0;
			for (int j = 0; j < nl; j++) {
				lp += cloud_dir * ls; float lh = (lp.y - cloud_base) / thick;
				if (lh > 1.0) break;
				od += cloud_d(lp, max(lh, 0.0), thick, lod + float(j) * 0.7, j < 2 ? 0.3 : 0.0) * ls; ls *= 1.9;
			}
			od *= sig;
			float beer = max(max(exp(-od), exp(-od * 0.20) * 0.34), exp(-od * 0.045) * 0.13);     // cheap multiple scattering
			float powder = 1.0 - 0.55 * exp(-d * sig * 190.0);
			vec3 S = cloud_sun * (beer * ph * powder * 1.16 + exp(-od * 1.4) * ph_edge * 0.16);
			// sky light reaches the outside of the heap, the inside and the base stay blue-grey
			float under = stratus < 0.98 ? max(cumulus_top(p.xz + cloud_offset, thick, lod + 1.5) - h * thick, 0.0) : 0.0; float open = mix(0.30 + 0.70 * exp(-under / 330.0), 1.0, stratus);
			S += (amb_top * open * clamp(h * 1.1 + 0.25, 0.0, 1.0) + amb_bottom * (1.0 - clamp(h * 1.3, 0.0, 1.0)) * mix(0.72, 1.0, stratus)) * mix(0.80, 0.55 + 0.45 * h + 0.22, stratus) * (1.0 - storm * 0.45 * (1.0 - h));
			if (stratus > 0.01) { float mo = textureLod(cloud_map, (p.xz + cloud_offset) / 15000.0 + 0.3, 0.0).r; if (storm > 0.01) mo = mix(mo, mo * 0.55 + 0.45 * textureLod(cloud_map, (p.zx - cloud_offset.yx * 0.6) / 5200.0, 0.0).g, storm); S *= mix(1.0, mix(1.42 - 0.80 * mo, 1.95 - 1.65 * mo, storm), stratus); }   // mottled underside of a closed deck, ragged under a storm
			float a = 1.0 - exp(-d * sig * st);
			C += T * a * S; depth += T * a * t; dw += T * a; T *= 1.0 - a;
			if (T < 0.012) { T = 0.0; break; }
		}
		t += st;
	}
	if (dw > 0.0) {
		// distant clouds sink into the haze
		float dist = depth / dw; float air = exp(-dist * 0.000022 * turbidity);
		air *= smoothstep(maxd, maxd * 0.45, dist);
		C *= air; T = mix(1.0, T, air);
	}
	return vec4(C, T);
}

// The haze is blue opposite the sun and golden beneath it: haze_away is the end away from the sun, haze_sun the other one.
// haze_color stands for the haze in the direction rd, here and in the two shaders that include this file.
uniform vec3 haze_sun = vec3(0.6);
vec3 haze_at(vec3 d) { float k = 0.5 + 0.5 * dot(d, sun_dir); return mix(haze_away, haze_sun, k * k * k); }
#define haze_color haze_at(rd)

// Extinction through the hazy ground layer along a ray to infinity / to a height
float haze_amount(vec3 rd, float top) {
	float path = min(top, fog_top) / max(rd.y, 0.0015); path = min(path, 160000.0);
	return 1.0 - exp(-path * fog_beta);
}

float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

#include "res://world/sky_signs.gdshaderinc"

// The underside of a low deck shines above the apron and the town and is black over the sea.
vec3 deck_light(vec3 rd, vec3 cam) {
	float hb = max(cloud_base - cam.y, 45.0); float up = max(rd.y, 0.006); float l = min(hb / up, 40000.0); vec2 p = cam.xz + rd.xz * l;
	vec2 a = vec2(max(abs(p.x) - 900.0, 0.0), p.y - 20.0); float h2 = hb * hb * 1.4 + 9000.0; float ea = pow(h2 / (h2 + dot(a, a)), 1.4);
	vec2 b = p - vec2(6200.0, 5200.0); vec2 c = p - vec2(-2500.0, 4300.0); float et = 1.0 / (1.0 + dot(b, b) / 1.1e7) + 0.45 / (1.0 + dot(c, c) / 6.0e6);
	float mo = textureLod(cloud_map, (p + cloud_offset) / 5200.0, 0.0).r * 0.55 + textureLod(cloud_map, (p.yx - cloud_offset) / 1700.0 + 0.4, 0.0).g * 0.45;
	mo = mix(0.30 + 1.45 * mo * mo * 1.6, 0.85, smoothstep(6000.0, 20000.0, l));
	return (deck_glow.rgb * ea + city_glow * deck_glow.w * et) * mo * exp(-fog_beta * 0.55 * l);
}

vec4 low_sky(vec3 eye, vec3 rd, vec2 px, int n, int nl, int na) {
	vec3 col = atmosphere(rd, sun_dir, na) * sun_gain;
	if (moon_gain > 0.0) col += atmosphere(rd, moon_dir, max(6, na / 2)) * moon_gain;
	float up = max(rd.y, 0.0);
	col += night_glow * (0.6 + 0.8 * exp(-up * 4.0));
	vec2 cd = normalize(vec2(0.79, 0.61)); float az = dot(normalize(rd.xz + 1e-5), cd);
	float glow = exp(-up * 7.0) * (0.35 + 0.65 * pow(0.5 + 0.5 * az, 5.0)) + 0.05;
	col += city_glow * glow;
	float T = 1.0;
	// high ice cloud and altocumulus, two flat layers
	if (rd.y > 0.01 && cirrus + alto > 0.01) {
		float fade = smoothstep(0.015, 0.16, rd.y);
		float tc = shell(rd, 9500.0); vec2 q = rd.xz * tc + cirrus_offset;
		float c1 = textureLod(cloud_map, q.yx / 61000.0, 0.0).b; float c2 = textureLod(cloud_map, q.yx / 23000.0 + 0.37, 0.0).b;
		float big = textureLod(cloud_map, q / 118000.0 + 0.2, 0.0).g;
		float a = clamp(c1 * 0.8 + c2 * 0.35 - 0.12, 0.0, 1.0) * smoothstep(0.62 - cirrus * 0.5, 0.95, big + 0.2) * cirrus;
		float mu = dot(rd, cloud_dir); vec3 lit = cloud_sun * (0.20 + 1.1 * hg(mu, 0.75)) + amb_top * 0.55;
		a = 1.0 - exp(-a * 1.7); a *= fade; col = mix(col, lit, a * 0.75); T *= 1.0 - a * 0.35;
		if (alto > 0.01) {
			float ta = shell(rd, 4200.0); vec2 qa = rd.xz * ta + cloud_offset * 0.8;
			float cells = textureLod(cloud_map, qa / 21000.0, 0.0).a; float m = textureLod(cloud_map, qa / 52000.0 + 0.6, 0.0).g;
			float aa = smoothstep(0.35, 0.95, cells * 0.75 + 0.35) * smoothstep(0.62, 0.95, m) * alto * fade;
			vec3 la = cloud_sun * (0.27 + 0.5 * hg(mu, 0.7)) * (0.75 + 0.35 * cells) + amb_top * 0.7; col = mix(col, la, aa * 0.85); T *= 1.0 - aa * 0.8;
		}
	}
	col = sky_veil(rd, col, T);
	vec4 c = clouds(rd, ign(px), n, nl);
	col = col * c.a + c.rgb; T *= c.a;
	col = sky_front(rd, col, T);
	// lightning inside the cloud
	float fl = flash.w * (exp((dot(rd, flash.xyz) - 1.0) * 14.0) + 0.10) * (1.0 - c.a);
	col += vec3(0.75, 0.82, 1.0) * fl;
	float hz = haze_amount(rd, mix(1e6, cloud_base, clamp(stratus * 2.0, 0.0, 1.0)));
	col = mix(col, haze_color * (1.0 + fl * 0.4), hz); T *= 1.0 - hz;
	if (g_murk.r > 0.0004) col = max(col + (murk_dir(eye, rd, min(max(cloud_base - eye.y, 60.0) / max(rd.y, 0.004), 30000.0)) - g_murk.rgb * MURK_FAR * hz) * smoothstep(0.05, 0.24, rd.y) + deck_light(rd, eye) * smoothstep(0.02, 0.10, rd.y), vec3(0.0));
	return vec4(col, T);
}

vec3 stars(vec3 rd, float px) {
	vec3 d = celestial * rd; vec3 a = abs(d); vec3 q; float face;
	if (a.x > a.y && a.x > a.z) { q = vec3(d.yz / a.x, sign(d.x)); face = 1.0; } else if (a.y > a.z) { q = vec3(d.xz / a.y, sign(d.y)); face = 3.0; } else { q = vec3(d.xy / a.z, sign(d.z)); face = 5.0; }
	vec3 sum = vec3(0.0);
	for (int l = 0; l < 2; l++) {
		float N = l == 0 ? 17.0 : 46.0; vec2 g = q.xy * N; vec2 id = floor(g);
		uvec3 s = uvec3(uint(int(id.x) + 512), uint(int(id.y) + 512), uint(face + q.z + 2.0) + uint(l) * 16u);
		s = s * uvec3(1664525u) + uvec3(1013904223u); s.x += s.y * s.z; s.y += s.z * s.x; s.z += s.x * s.y; s ^= s >> uvec3(16u); s.x += s.y * s.z; s.y += s.z * s.x; s.z += s.x * s.y;
		vec3 r = vec3(s & uvec3(0xffffu)) / 65535.0; vec2 c = (id + 0.15 + 0.7 * r.xy) / N; vec3 sd;
		if (face < 2.0) sd = vec3(q.z, c); else if (face < 4.0) sd = vec3(c.x, q.z, c.y); else sd = vec3(c, q.z);
		sd = normalize(sd); float ang = length(sd - d);
		float mag = l == 0 ? pow(r.z, 11.0) * 2.6 + pow(r.z, 3.0) * 0.16 : pow(r.z, 4.0) * 0.085;
		if (l == 1 && fract(r.z * 91.7) > 0.55) mag = 0.0;
		float w = max(px * 0.62, 0.00040); float k = exp(-ang * ang / (w * w)) * min(1.0, 0.0000011 / (w * w));
		vec3 tint = mix(vec3(1.0, 0.80, 0.62), vec3(0.72, 0.84, 1.0), fract(r.z * 37.0 + r.x));
		sum += mix(vec3(1.0), tint, 0.7) * mag * k;
	}
	// Milky Way
	vec3 gal = normalize(vec3(0.46, 0.52, -0.72)); float b = dot(d, gal); vec3 u = normalize(cross(gal, vec3(0.0, 1.0, 0.0))); float lon = atan(dot(d, cross(gal, u)), dot(d, u));
	float n = texture(cloud_map, vec2(lon * 0.32, b * 0.9)).r * 0.6 + texture(cloud_map, vec2(lon * 1.3, b * 3.1)).g * 0.5;
	float band = exp(-b * b * 26.0) * (0.35 + 0.65 * smoothstep(-2.6, 1.2, lon)) * smoothstep(0.25, 0.95, n) * (1.0 - 0.7 * exp(-b * b * 700.0) * smoothstep(0.35, 0.6, n));
	return sum * 1.6 + vec3(0.80, 0.86, 1.0) * band * 0.018;
}
