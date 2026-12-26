shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
// Segment digits and light bars behind a dark filter. uv runs over the window, 0..1.
global uniform float g_tower_y;      // height of the tower model above the ground
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l = vec3(0.0);
uniform vec3 room_l2 = vec3(0.0);
uniform vec3 lamp_l = vec3(0.0);
uniform float flash = 0.0;
instance uniform vec3 level = vec3(0.45, 0.45, 0.2);
instance uniform vec4 lit = vec4(1.0, 0.2, 0.05, 1.5);
instance uniform vec4 low = vec4(1.0, 0.06, 0.03, 0.0);    // colour of a bar below its limit; a = the limit
instance uniform vec4 d0 = vec4(0.0);                      // segments of digits 0..3 as numbers: a=1 b=2 c=4 d=8 e=16 f=32 g=64 dot=128
instance uniform vec4 d1 = vec4(0.0);
instance uniform vec4 form = vec4(0.0, 4.0, 1.0, 0.0);     // 0 digits, 1 bar | how many | width / height of the window | value of the bar
varying float wy;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
float seg(vec2 p, vec2 a, vec2 b, float w) {               // a bar with pointed ends
	vec2 d = b - a; float L = length(d); d /= L; vec2 q = p - a; float t = dot(q, d); float s = abs(dot(q, vec2(-d.y, d.x)));
	return max(s - w, max(s - t, s - (L - t)) * 0.75);
}
void fragment() {
	float n = form.y; vec2 px = fwidth(UV); float aa = max(px.y * 1.2, 0.0005); float on = 0.0; float ghost = 0.0; vec3 col = lit.rgb; float halo = 0.0;
	if (form.x < 0.5) {
		vec2 p = vec2(UV.x * n, 1.0 - UV.y); int i = clamp(int(p.x), 0, 7); p.x = fract(p.x); float cell = form.z / n;          // cell: width of a digit, window height = 1
		vec2 q = vec2((p.x - 0.5) * cell, p.y - 0.5); q.x += -q.y * -0.09 * -1.0; float h = 0.36; float w = min(0.21, cell * 0.34); float t = 0.042; float g = 0.012;
		int bits = int((i < 4 ? d0[i] : d1[i - 4]) + 0.5);
		vec2 P[6] = vec2[](vec2(-w, h), vec2(w, h), vec2(w, 0.0), vec2(w, -h), vec2(-w, -h), vec2(-w, 0.0));
		ivec2 S[7] = ivec2[](ivec2(0, 1), ivec2(1, 2), ivec2(2, 3), ivec2(4, 3), ivec2(5, 4), ivec2(0, 5), ivec2(5, 2));
		for (int k = 0; k < 7; k++) {
			vec2 a = P[S[k].x]; vec2 b = P[S[k].y]; vec2 d = normalize(b - a) * g; float s = seg(q, a + d, b - d, t); float m = smoothstep(aa, -aa, s);
			if ((bits & (1 << k)) != 0) { on = max(on, m); halo = max(halo, exp(-max(s, 0.0) * 26.0)); } else ghost = max(ghost, m);
		}
		float s = length(q - vec2(w + 0.085, -h)) - 0.045; float m = smoothstep(aa, -aa, s); if ((bits & 128) != 0) { on = max(on, m); halo = max(halo, exp(-max(s, 0.0) * 26.0)); } else ghost = max(ghost, m * step(0.62, cell));
	} else {
		bool tall = form.z < 1.0; float along = tall ? 1.0 - UV.y : UV.x; float across = tall ? UV.x : UV.y; float len = tall ? 1.0 / form.z : form.z;
		float x = along * n; int i = int(x); vec2 q = vec2((fract(x) - 0.5) * len / n, across - 0.5); vec2 d = abs(q) - vec2(0.36 * len / n, 0.33); float s = max(d.x, d.y); float m = smoothstep(aa, -aa, s);
		if ((float(i) + 0.5) / n < form.w) { on = m * (0.85 + 0.15 * smoothstep(0.4, 0.0, length(q))); halo = exp(-max(s, 0.0) * 14.0); } else ghost = m;
		if (form.w < low.a) col = low.rgb;
	}
	vec3 e = level.x * (sky_l + flash) + level.y * mix(room_l2, room_l, smoothstep(48.4, 50.0, wy - g_tower_y)) + level.z * lamp_l;
	ALBEDO = mix(vec3(0.012, 0.010, 0.010), col * 0.020 + 0.011, ghost); ROUGHNESS = 0.16; SPECULAR = 0.5; METALLIC = 0.0;
	IRRADIANCE = vec4(e, 1.0); AO = clamp(dot(level, vec3(1.2)) + 0.2, 0.0, 1.0);
	EMISSION = lit.a * (col * on + col * 0.045 * halo * (1.0 - on));
}
