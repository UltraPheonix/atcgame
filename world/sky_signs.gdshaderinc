// What the weather sends ahead (endless play): a veil of ice cloud with a halo before a warm front, the dark wall of a cold front or a shower on the horizon, a rainbow behind it.
// All of it is off while the uniforms are zero. World.gd sets them from Sim.weather.
uniform float veil = 0.0;               // 0..1 thin high cloud over the whole sky
uniform vec4 walls[5];                  // direction (x, z), half its width in radians, how dark 0..1
uniform vec4 wall_more[5];              // height of the cloud base (tan of the angle), top of the shaft, drift of the streaks, white of snow
uniform float bow = 0.0;                // 0..1 rainbow

vec3 sky_veil(vec3 rd, vec3 col, inout float T) {
	if (veil < 0.01) return col;
	float tc = shell(rd, 9000.0); vec2 q = rd.xz * tc + cirrus_offset * 0.8;
	float n = textureLod(cloud_map, q / 74000.0 + 0.11, 0.0).g * 0.6 + textureLod(cloud_map, q.yx / vec2(9000.0, 52000.0), 0.0).b * 0.4;      // long threads
	float a = veil * smoothstep(0.02, 0.24, rd.y) * mix(0.35 + 0.65 * n, 0.92, veil * veil * 0.7);
	float mu = dot(rd, cloud_dir); vec3 lit = cloud_sun * (0.10 + 0.50 * hg(mu, 0.80)) + amb_top * 0.95;
	col = mix(col, lit, a * 0.62); T *= 1.0 - a * 0.55;
	// the ring at 22 degrees, sharp and reddish inside, soft outside
	float ang = degrees(acos(clamp(mu, -1.0, 1.0))); float d = ang - 21.8;
	vec3 ring = vec3(smoothstep(-0.7, 0.3, d), smoothstep(-0.35, 0.65, d), smoothstep(0.0, 1.0, d)) * exp(-max(d, 0.0) * 0.42) * smoothstep(9.0, 2.0, d);
	col += cloud_sun * ring * 0.034 * a * smoothstep(0.35, 0.8, veil); col *= 1.0 - 0.07 * a * smoothstep(-0.4, -1.4, d) * smoothstep(-15.0, -4.0, d) * smoothstep(0.35, 0.8, veil);
	return col;
}

vec3 sky_front(vec3 rd, vec3 col, inout float T) {
	vec2 flat_d = normalize(rd.xz + 1e-5); float el = max(rd.y, 0.0) / max(length(rd.xz), 1e-3);
	for (int i = 0; i < 5; i++) {
		vec4 w = walls[i]; if (w.w < 0.01) continue;
		vec4 m = wall_more[i]; float az = acos(clamp(dot(flat_d, w.xy), -1.0, 1.0)); float side = flat_d.x * w.y - flat_d.y * w.x;
		float e = textureLod(cloud_map, vec2(side * 1.7 + m.z, el * 1.4 + float(i) * 0.23), 0.0).r - 0.5; float across = smoothstep(1.18, 0.62, (az + e * 0.35 * w.z) / w.z); if (across <= 0.0) continue;
		// rain falls in streaks that lean with the wind, under a ragged dark base
		float st = textureLod(cloud_map, vec2(side * 6.5 + el * 2.0 + m.z, el * 0.25 + float(i) * 0.4), 0.0).g; float shaft = smoothstep(m.x * 1.10, m.x * 0.80, el) * (0.55 + 0.45 * st);
		float base = smoothstep(m.x * 0.72, m.x * 0.98, el + e * 0.25 * m.x) * smoothstep(m.y, m.x * 1.1, el + e * 0.5 * m.x);
		vec3 grey = haze_color * mix(vec3(0.44, 0.48, 0.54), vec3(0.86, 0.89, 0.94), m.w); float a = across * w.w * max(shaft * 0.80, base * 0.92);
		col = mix(col, grey * mix(1.0, 0.72, base * (1.0 - m.w)), a); T *= 1.0 - a;
	}
	if (bow > 0.01) {
		float ang = degrees(acos(clamp(dot(rd, -sun_dir), -1.0, 1.0))); float x = (42.4 - ang) / 2.0; float y = (ang - 50.4) / 3.2; float low = smoothstep(0.55, 0.05, rd.y);
		vec3 c1 = vec3(smoothstep(0.0, 0.16, x) * smoothstep(0.52, 0.22, x), smoothstep(0.20, 0.45, x) * smoothstep(0.78, 0.5, x), smoothstep(0.48, 0.74, x) * smoothstep(1.06, 0.8, x));
		vec3 c2 = vec3(smoothstep(0.0, 0.16, y) * smoothstep(0.52, 0.22, y), smoothstep(0.20, 0.45, y) * smoothstep(0.78, 0.5, y), smoothstep(0.48, 0.74, y) * smoothstep(1.06, 0.8, y));
		col += sun_disc / max(max(sun_disc.r, max(sun_disc.g, sun_disc.b)), 0.001) * (c1 + 0.28 * c2 + 0.05 * smoothstep(42.0, 30.0, ang)) * bow * low * dot(haze_color, vec3(0.3333)) * 0.42;
	}
	return col;
}
