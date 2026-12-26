shader_type spatial;
// Flocks. INSTANCE_CUSTOM = two random numbers, place in the flock, number of the flock. fa: middle and width of each flock, fb: share in the air,
// fear, how many (negative: geese), direction of flight. Every bird circles on its own ring, lands on its own spot and folds its wings there.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, skip_vertex_transform;
uniform float goose = 0.0;
uniform float t = 0.0;
uniform vec4 fa[8];
uniform vec4 fb[8];
varying vec3 col; varying vec3 wn;
float h1(float x) { return fract(sin(x * 91.7 + 1.3) * 43758.5453); }
vec3 place(vec4 id, vec4 a, vec4 b, float time, out float air) {
	float s = id.x, r2 = id.y, k = id.z; float n = abs(b.z); vec2 g = vec2(cos(s * 6.2832 * 3.0 + k), sin(s * 6.2832 * 3.0 + k)) * sqrt(r2) * a.w;                       // seat in the grass
	air = smoothstep(0.0, 0.55, b.x * 1.55 - h1(s * 7.0 + k) * 0.55);                                                                                           // not all at once
	vec3 seat = vec3(a.x + g.x * 1.25 + sin(time * 0.05 * (0.5 + s) + k) * 1.5, 0.05, a.z + g.y * 0.8 + cos(time * 0.04 * (0.5 + r2) + k * 2.0) * 1.5); vec3 fly;
	if (goose < 0.5) {
		float dir = 1.0; float w = (0.20 + 0.13 * s) * dir; float ph = s * 6.2832 + k * 0.7; float R = a.w * (0.9 + 1.5 * r2) + 10.0; float ang = time * w + ph; vec2 drift = vec2(sin(time * 0.071 + a.x), cos(time * 0.053 + a.z)) * a.w * 0.8;
		fly = vec3(a.x + cos(ang) * R + drift.x + sin(time * 0.37 + ph) * 5.0, 9.0 + 26.0 * h1(k + s) + 6.0 * sin(time * 0.23 + ph * 2.0) + 3.0 * sin(time * 0.61 + s * 9.0), a.z + sin(ang) * R * 0.75 + drift.y + cos(time * 0.31 + ph) * 5.0);
	} else {                                                                                                                                                  // geese keep a line
		float side = mod(k, 2.0) < 0.5 ? -1.0 : 1.0; float row = floor((k + 1.0) * 0.5); float h = b.w; vec2 f = vec2(sin(h), -cos(h)), r = vec2(-f.y, f.x); float turn = time * 0.055; vec2 c = vec2(cos(turn), sin(turn)) * 85.0 * (1.0 - b.y); if (b.y < 0.5) { f = vec2(-sin(turn), cos(turn)); r = vec2(-f.y, f.x); }
		vec2 q = c - f * row * 2.6 + r * side * row * 2.1 + vec2(sin(time * 0.9 + k), cos(time * 0.7 + k * 2.0)) * 0.35; fly = vec3(a.x + q.x, 24.0 + 1.2 * sin(time * 0.5 + k * 0.4) + 14.0 * b.y, a.z + q.y);
	}
	vec2 away = vec2(sin(b.w), -cos(b.w)); vec2 burst = normalize(g + vec2(0.01)) * 0.55 + away; fly.xz += burst * b.y * (26.0 + 46.0 * s); fly.y += b.y * (4.0 + 22.0 * r2);
	return mix(seat, fly, air);
}
void vertex() {
	vec4 id = INSTANCE_CUSTOM; int f = int(id.w + 0.5); vec4 a = fa[f], b = fb[f]; bool mine = (b.z < 0.0) == (goose > 0.5); float zone = floor(COLOR.r * 255.0 + 0.5), out_ = COLOR.a;
	if (!mine || id.z >= abs(b.z)) { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }
	else {
		float air, a2; vec3 p = place(id, a, b, t, air), p2 = place(id, a, b, t + 0.25, a2); vec3 v = (p2 - p) * 4.0; float sp = length(v.xz); vec3 fw = sp > 0.6 ? normalize(v) : normalize(vec3(sin(id.x * 6.28 + floor(t * 0.13 + id.y * 9.0)), 0.0, cos(id.x * 6.28 + floor(t * 0.13 + id.y * 9.0)))); fw.y *= 0.5; fw = normalize(fw);
		vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0))); vec3 v3 = place(id, a, b, t + 0.6, a2) - p2; float turn = clamp(dot(normalize(vec3(v3.x, 0.0, v3.z) + 1e-4), rt) * 1.4, -0.75, 0.75); vec3 up = normalize(cross(rt, fw) + rt * turn * air); rt = normalize(cross(fw, up)); up = cross(rt, fw);
		float rate = goose > 0.5 ? 4.2 : 3.0 + id.x; float glide = goose > 0.5 ? 1.0 : smoothstep(-0.2, 0.7, sin(t * (0.5 + 0.4 * id.y) + id.x * 20.0) + b.y * 2.0 + max(v.y, 0.0) * 0.5 + (1.0 - air) * 2.0); float beat = sin(t * rate * 6.2832 + id.x * 40.0 - out_ * 0.9);
		vec3 q = VERTEX; float ax = abs(q.x); float lift = (beat * 0.52 * glide + 0.20 * (1.0 - glide) + 0.08) * smoothstep(0.0, 1.0, out_); float bend = lift * ax - out_ * out_ * ax * 0.12;
		q.y += bend * air; q.x *= mix(1.0, 1.0 - 0.10 * abs(beat) * glide, air); float fold = 1.0 - air; if (out_ > 0.02 && zone != 4.0) { q.x = mix(q.x, sign(q.x) * (0.045 + 0.05 * goose + 0.03 * out_), fold); q.z = mix(q.z, q.z * 0.55 + out_ * 0.18, fold); q.y = mix(q.y, 0.045 - 0.05 * out_, fold); }
		if (zone == 2.0 || zone == 4.0) { q.y += fold * (goose > 0.5 ? 0.30 : 0.10) * smoothstep(-0.18, -0.5, q.z); q.z = mix(q.z, q.z * 0.78, fold); } q.y += fold * (goose > 0.5 ? 0.30 : 0.16);
		vec3 w = p + rt * q.x + up * q.y - fw * q.z; vec4 c = VIEW_MATRIX * vec4(p, 1.0); float px = 2.0 * length(c.xyz) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y); float grow = clamp((goose > 0.5 ? 1.7 : 2.0) * px / 1.3, 1.0, 3.2); w = p + (w - p) * grow; w.y = max(w.y, 0.02);
		vec4 e = VIEW_MATRIX * vec4(w, 1.0); VERTEX = e.xyz; POSITION = PROJECTION_MATRIX * e; vec3 n = normalize(rt * NORMAL.x + up * NORMAL.y - fw * NORMAL.z); NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz); wn = n;
		if (goose < 0.5) col = zone < 0.5 ? vec3(0.40, 0.43, 0.46) : zone < 2.5 ? vec3(0.86) : zone < 3.5 ? vec3(0.035) : zone < 4.5 ? vec3(0.75, 0.45, 0.04) : vec3(0.85); else col = zone < 0.5 ? vec3(0.17, 0.13, 0.095) : zone < 1.5 ? vec3(0.36, 0.31, 0.25) : zone < 2.5 ? vec3(0.020) : zone < 3.5 ? vec3(0.07, 0.055, 0.045) : zone < 4.5 ? vec3(0.02) : vec3(0.55);
	}
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.9; NORMAL = FRONT_FACING ? NORMAL : -NORMAL; BACKLIGHT = col * 0.25; }
