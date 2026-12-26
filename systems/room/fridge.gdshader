shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;
// The inside of the fridge, painted on one square: the ray is followed into a box with two glass shelves and some food, so that no hole is needed in the cupboard.
uniform float lamp = 1.0;           // the light inside
uniform vec3 room = vec3(0.10);     // light falling in from the cab
uniform vec3 size = vec3(0.55, 0.69, 0.46);
varying vec3 at;
varying vec3 eye;
void vertex() { at = VERTEX; eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz; }
vec2 tube(vec3 o, vec3 d, vec2 c, float r, float y0, float y1) {      // distance, 1 = hit the top
	vec2 p = o.xz - c; float a = dot(d.xz, d.xz); float b = dot(p, d.xz); float q = b * b - a * (dot(p, p) - r * r); if (q < 0.0) return vec2(1e5, 0.0);
	float t = (-b - sqrt(q)) / a; float y = o.y + d.y * t; if (t > 0.0 && y > y0 && y < y1) return vec2(t, 0.0);
	float u = (y1 - o.y) / d.y; vec3 h = o + d * u; if (u > 0.0 && length(h.xz - c) < r) return vec2(u, 1.0); return vec2(1e5, 0.0);
}
vec2 brick(vec3 o, vec3 d, vec3 lo, vec3 hi) {
	vec3 a = (lo - o) / d; vec3 b = (hi - o) / d; vec3 n = min(a, b); vec3 f = max(a, b); float t = max(max(n.x, n.y), n.z); if (t < 0.0 || t > min(min(f.x, f.y), f.z)) return vec2(1e5, 0.0); return vec2(t, n.y >= max(n.x, n.z) ? 2.0 : (n.x > n.z ? 1.0 : 3.0));
}
void fragment() {
	vec3 o = at; vec3 d = normalize(at - eye); vec3 h = size * vec3(0.5, 0.5, 1.0); vec3 far = (vec3(sign(d.x) * h.x, sign(d.y) * h.y, -h.z) - o) / d; float t = min(min(far.x, far.y), far.z);
	vec3 p = o + d * t; vec3 n = far.x <= t ? vec3(-sign(d.x), 0, 0) : (far.y <= t ? vec3(0, -sign(d.y), 0) : vec3(0, 0, 1)); vec3 c = vec3(0.80, 0.82, 0.83); if (n.z > 0.5) c *= 1.0 - 0.06 * step(0.5, fract(p.x * 14.0));
	float y1 = -0.075; float y2 = 0.135; vec2 r;
	r = tube(o, d, vec2(-0.17, -0.16), 0.038, y2, y2 + 0.15); if (r.x < t) { t = r.x; p = o + d * t; n = r.y > 0.5 ? vec3(0, 1, 0) : normalize(vec3(p.x + 0.17, 0, p.z + 0.16)); c = p.y > y2 + 0.125 ? vec3(0.75, 0.08, 0.06) : vec3(0.72, 0.36, 0.05); }
	r = tube(o, d, vec2(-0.06, -0.20), 0.045, y2, y2 + 0.09); if (r.x < t) { t = r.x; p = o + d * t; n = r.y > 0.5 ? vec3(0, 1, 0) : normalize(vec3(p.x + 0.06, 0, p.z + 0.20)); c = vec3(0.90, 0.90, 0.86); if (abs(p.y - y2 - 0.045) < 0.022) c = vec3(0.10, 0.36, 0.62); }
	r = brick(o, d, vec3(0.05, y2, -0.30), vec3(0.20, y2 + 0.07, -0.12)); if (r.x < t) { t = r.x; p = o + d * t; n = r.y > 2.5 ? vec3(0, 0, 1) : (r.y > 1.5 ? vec3(0, 1, 0) : vec3(-1, 0, 0)); c = vec3(0.86, 0.78, 0.40); }
	r = brick(o, d, vec3(-0.20, y1, -0.28), vec3(-0.11, y1 + 0.17, -0.19)); if (r.x < t) { t = r.x; p = o + d * t; n = r.y > 2.5 ? vec3(0, 0, 1) : (r.y > 1.5 ? vec3(0, 1, 0) : vec3(1, 0, 0)); c = p.y > y1 + 0.10 ? vec3(0.92, 0.92, 0.90) : vec3(0.16, 0.42, 0.70); }
	for (int i = 0; i < 3; i++) { vec2 m = vec2(0.0 + float(i) * 0.082, -0.19 + 0.03 * float(i % 2)); r = tube(o, d, m, 0.033, y1, y1 + 0.115); if (r.x < t) { t = r.x; p = o + d * t; n = r.y > 0.5 ? vec3(0, 1, 0) : normalize(vec3(p.x - m.x, 0, p.z - m.y)); c = r.y > 0.5 ? vec3(0.55) : (i == 1 ? vec3(0.70, 0.10, 0.08) : vec3(0.12, 0.40, 0.22)); } }
	r = brick(o, d, vec3(-0.24, -0.335, -0.40), vec3(0.24, -0.16, -0.06)); if (r.x < t) { t = r.x; p = o + d * t; n = r.y > 2.5 ? vec3(0, 0, 1) : (r.y > 1.5 ? vec3(0, 1, 0) : vec3(1, 0, 0)); float g = smoothstep(0.05, 0.0, length((p.xy - vec2(-0.10, -0.27)) * vec2(1.0, 1.2)) - 0.04); c = mix(vec3(0.62, 0.68, 0.70), vec3(0.20, 0.45, 0.12), g * 0.8); c = mix(c, vec3(0.72, 0.16, 0.08), smoothstep(0.03, 0.0, length(p.xy - vec2(0.09, -0.29)) - 0.03) * 0.8); }
	vec3 bulb = vec3(0.0, h.y - 0.03, -0.10); vec3 l = bulb - p; float k = max(dot(n, normalize(l)), 0.0) * 0.030 / (dot(l, l) + 0.02) + 0.16; vec3 e = c * (vec3(1.0, 0.95, 0.84) * k * 2.6 * lamp + room * (1.0 - 0.6 * clamp(-p.z / h.z, 0.0, 1.0)));
	// glass shelves: a bright front edge and a faint sheen
	for (int i = 0; i < 2; i++) { float y = i == 0 ? y1 : y2; float u = (y - o.y) / d.y; vec3 q = o + d * u; if (u > 0.0 && u < t && abs(q.x) < h.x && q.z < -0.04) e = mix(e, vec3(0.75, 0.90, 0.88) * (0.25 * lamp + room), q.z > -0.052 ? 0.75 : 0.10); }
	if (length(p - bulb) < 0.05) e += vec3(1.6, 1.5, 1.3) * lamp;
	ALBEDO = e;
}
