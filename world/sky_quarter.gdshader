shader_type sky;
render_mode use_quarter_res_pass;
#include "res://world/sky_common.gdshaderinc"
void sky() {
	vec3 rd = EYEDIR;
	if (AT_CUBEMAP_PASS && AT_QUARTER_RES_PASS) {
		COLOR = vec3(0.0);      // the reflections have a small pass of their own too, which nobody reads
	} else if (AT_CUBEMAP_PASS) {
		// ambient light and rough reflections: cheap, no discs or stars
		vec3 q = rd; q.y = abs(q.y) + 0.002; q = normalize(q);
		vec3 c = low_sky(POSITION, q, vec2(3.0, 7.0), 10, 2, 8).rgb;
		COLOR = mix(ground_color, c, smoothstep(-0.42, -0.06, rd.y));
	} else if (AT_QUARTER_RES_PASS) {
		vec4 c = vec4(0.0);
		if (rd.y > -0.09) c = low_sky(POSITION, normalize(vec3(rd.x, max(rd.y, 0.0), rd.z)), floor(SKY_COORDS * 4096.0), steps, 4, 14);
		else c.rgb = haze_color;
		COLOR = c.rgb; ALPHA = c.a;
	} else {
		vec4 c = QUARTER_RES_COLOR; vec3 col = c.rgb; float T = clamp(c.a, 0.0, 1.0);
		float px = length(fwidth(rd));
		if (rd.y > -0.01) {
			float vis = T * smoothstep(-0.006, 0.0, rd.y);
			float cs = dot(rd, sun_dir); float ang = sqrt(max(0.0, 2.0 - 2.0 * cs));
			float R = 0.00485; float disc = smoothstep(R + px, R - px * 0.5, ang);
			col += sun_disc * disc * (0.45 + 0.55 * sqrt(max(0.0, 1.0 - ang * ang / (R * R)))) * vis;
			col += sun_disc * (0.0035 * exp(-ang * 26.0) + 0.020 * exp(-ang * 150.0)) * (0.25 + 0.75 * vis) * smoothstep(-0.05, 0.02, sun_dir.y) * sqrt(vis + 0.02);
			float occ = 0.0;
			if (moon_dir.y > -0.02) {
				float Rm = 0.0058; vec3 mr = normalize(cross(vec3(0.0, 1.0, 0.0), moon_dir)); vec3 mu = cross(moon_dir, mr);
				vec2 m = vec2(dot(rd, mr), dot(rd, mu)) / Rm;
				if (dot(rd, moon_dir) > 0.0 && dot(m, m) < 1.25) {
					vec4 mt = texture(moon_tex, vec2(0.5 + 0.5 * m.x, 0.5 - 0.5 * m.y)); vec3 nn = normalize(mr * m.x + mu * m.y - moon_dir * sqrt(max(0.0, 1.0 - dot(m, m))));
					float lit = smoothstep(-0.03, 0.22, dot(nn, sun_dir)); occ = mt.a;
					col += mt.rgb * mt.a * lit * vis * mix(0.30, 1.35, smoothstep(0.05, 0.5, star_vis)) * mix(vec3(1.0, 0.72, 0.45), vec3(1.0, 0.97, 0.90), smoothstep(0.0, 0.25, moon_dir.y));
				}
				float ma = length(rd - moon_dir); col += vec3(0.75, 0.82, 1.0) * (0.030 * exp(-ma * 30.0) + 0.008 * exp(-ma * 7.0)) * (0.3 + 0.7 * vis) * step(0.0001, moon_gain) * smoothstep(-0.02, 0.05, moon_dir.y) * sqrt(vis + 0.03);
			}
			if (star_vis > 0.001) col += stars(rd, px) * star_vis * vis * vis * (1.0 - occ) * smoothstep(0.0, 0.25, rd.y);
		}
		COLOR = col;
	}
}
