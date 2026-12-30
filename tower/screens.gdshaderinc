// Light that the screens of a room throw on desks, hands and faces. tower/glow.gd writes the places of the nearest groups of screens into g_screens
// (column i: place and size, front, reach) and their average colour into g_screen_look (column i-1, square roots). Column 0 is the count.
global uniform sampler2D g_screens;
global uniform sampler2D g_screen_look;

/// p, n: point and normal in the world. Returns light to add to IRRADIANCE.
vec3 screen_light(vec3 p, vec3 n) {
	vec4 head = texelFetch(g_screens, ivec2(0, 0), 0); if (head.y != 0.25) return vec3(0.0);      // no texture yet
	vec3 e = vec3(0.0); int c = int(head.x);
	for (int i = 1; i <= c; i++) {
		vec4 a = texelFetch(g_screens, ivec2(i, 0), 0); vec3 d = a.xyz - p; float q = dot(d, d); if (q > 12.0) continue;
		vec4 f = texelFetch(g_screens, ivec2(i, 1), 0); float r = sqrt(q) + 0.001;
		float out_ = max(-dot(d, f.xyz) / r + 0.10, 0.0) / 1.10; float in_ = max(dot(d, n) / r + 0.22, 0.0) / 1.22;      // a screen is wide: light also reaches faces that look a little away
		if (out_ * in_ <= 0.0) continue;
		vec3 look = texelFetch(g_screen_look, ivec2(i - 1, 0), 0).rgb; e += look * look * (f.w * out_ * in_ / (q + a.w * 0.32 + 0.02) * (1.0 - q / 12.0));
	}
	return e;
}
