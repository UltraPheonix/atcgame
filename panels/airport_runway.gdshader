shader_type canvas_item;
// One runway of the airfield map, painted by its real condition. Thirds from the west; the borders between them melt into each other.
uniform vec2 size = vec2(1275.0, 46.0);
uniform vec4 a[3];                           // water, snow, slush, ice (mm)
uniform vec4 b[3];                           // rubber 0..1, treated 0..1, fog 0..1, -
uniform float seed = 0.0;

float h1(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
vec2 h2(vec2 p) { return vec2(h1(p), h1(p + 19.7)); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1 + 7.3) * 0.28 + noise(p * 4.3 + 3.1) * 0.17; }
vec2 cracks(vec2 p) {                        // distance to the nearest crack, and a number for each floe
	vec2 i = floor(p); float d1 = 9.0; float d2 = 9.0; float id = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = i + vec2(float(x), float(y)); vec2 q = g + h2(g) - p; float d = dot(q, q); if (d < d1) { d2 = d1; d1 = d; id = h1(g + 5.0); } else if (d < d2) d2 = d; }
	return vec2(sqrt(d2) - sqrt(d1), id);
}

void fragment() {
	vec2 p = UV * size; float x = UV.x * 3.0; float j = (fbm(p * 0.05 + seed) - 0.5) * 0.22; x += j;
	vec4 u = mix(mix(a[0], a[1], smoothstep(0.90, 1.10, x)), a[2], smoothstep(1.90, 2.10, x));
	vec4 w = mix(mix(b[0], b[1], smoothstep(0.90, 1.10, x)), b[2], smoothstep(1.90, 2.10, x));
	float n = fbm(p * 0.06 + seed * 3.0); float grit = noise(p * 0.9); float across = abs(UV.y - 0.5) * 2.0;
	vec3 c = vec3(0.105, 0.128, 0.145) * (0.90 + 0.14 * grit + 0.14 * n);
	// rubber: dark streaks where the wheels touch
	float lane = smoothstep(0.75, 0.15, abs(across - 0.28)) * (0.55 + 0.45 * noise(vec2(p.x * 0.02, p.y * 0.8)));
	float zone = max(smoothstep(0.05, 0.10, UV.x) * smoothstep(0.32, 0.18, UV.x), smoothstep(0.95, 0.90, UV.x) * smoothstep(0.68, 0.82, UV.x));
	c = mix(c, vec3(0.030, 0.036, 0.042), clamp(w.r * lane * (0.35 + 1.0 * zone), 0.0, 0.85));
	// water: first a dark sheen, then puddles with the sky in them
	float wet = smoothstep(0.03, 0.35, u.x); vec3 sky = vec3(0.30, 0.52, 0.66);
	c = mix(c, c * vec3(0.52, 0.66, 0.84), wet * 0.85);
	float ripple = noise(vec2(p.x * 0.22 + TIME * 0.9, p.y * 0.42 - TIME * 0.35)) * noise(vec2(p.x * 0.13 - TIME * 0.6, p.y * 0.55 + TIME * 0.2));
	float pool = smoothstep(0.66 - clamp(u.x * 0.095, 0.0, 0.55), 0.74 - clamp(u.x * 0.07, 0.0, 0.45), n * 0.75 + 0.12 + 0.10 * across);
	c = mix(c, sky * (0.42 + 1.5 * ripple), wet * pool * 0.75); c += sky * smoothstep(0.42, 0.62, ripple) * wet * 0.22;
	// ice: cold floes with bright cracks
	float ice = smoothstep(0.02, 0.30, u.w); vec2 k = cracks(p * 0.042 + seed); vec3 cold = mix(vec3(0.30, 0.50, 0.60), vec3(0.52, 0.74, 0.82), k.y * 0.7 + grit * 0.2);
	float glint = smoothstep(0.965, 1.0, h1(floor(p * 0.5) + floor(TIME * 2.0 + k.y * 9.0))) * 0.8;
	c = mix(c, cold + vec3(0.42, 0.40, 0.36) * smoothstep(0.07, 0.0, k.x) + glint, ice * (0.74 - 0.25 * across * grit));
	// slush and snow: patches that close as it gets deeper
	float sl = smoothstep(0.72 - clamp(u.z * 0.16, 0.0, 0.62), 0.80 - clamp(u.z * 0.10, 0.0, 0.42), n * 0.7 + grit * 0.18 + 0.08) * smoothstep(0.05, 0.3, u.z);
	c = mix(c, vec3(0.40, 0.46, 0.50) * (0.80 + 0.34 * grit), sl * 0.9);
	float sn = smoothstep(0.74 - clamp(u.y * 0.17, 0.0, 0.70), 0.84 - clamp(u.y * 0.12, 0.0, 0.52), n * 0.72 + grit * 0.10 + 0.14 * across + 0.06) * smoothstep(0.05, 0.4, u.y);
	c = mix(c, mix(vec3(0.70, 0.77, 0.83), vec3(0.90, 0.94, 0.96), n + grit * 0.25), sn * 0.95);
	// a treated runway carries fine grains
	c += vec3(0.10, 0.30, 0.26) * smoothstep(0.90, 0.97, h1(floor(p * 0.45))) * w.g * (1.0 - sn);
	c = mix(c, vec3(0.50, 0.58, 0.63), w.b * 0.30 * (0.5 + n));
	vec2 e = min(p, size - p); COLOR = vec4(c * (0.80 + 0.20 * smoothstep(0.0, 6.0, e.y)), smoothstep(0.0, 1.5, min(e.x, e.y)));
}
