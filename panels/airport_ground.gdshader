shader_type canvas_item;
// The ground of the airfield map: grass at dusk, snow lying on it, wind drifting over it (a burst of wind opens like a flower) and fog in its true places.
// Everything moves here, so the script never has to redraw it. Sizes are pixels of the map.
uniform vec2 size = vec2(1600.0, 480.0);
uniform vec2 wind = vec2(8.0, 0.0);          // where the air goes, kt, x east, y south
uniform vec4 burst = vec4(0.0);              // x, y (px), radius (px), strength (kt)
uniform vec3 fog_n = vec3(0.0);              // 0..1 west, middle, east, along the north runway
uniform vec3 fog_s = vec3(0.0);
uniform float white = 0.0;                   // snow on the grass
uniform float wet = 0.0;
uniform vec2 rows = vec2(118.0, 262.0);      // y of the two runways

float h1(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1 + 7.3) * 0.28 + noise(p * 4.3 + 3.1) * 0.17; }
vec2 air(vec2 p) {
	vec2 v = wind;
	if (burst.w > 0.5) { vec2 d = p - burst.xy; float q = length(d) / max(burst.z, 1.0); v += normalize(d + 0.001) * burst.w * q * exp(0.5 * (1.0 - q * q)); }
	return v;
}
float third(vec3 f, float x) { return mix(mix(f.x, f.y, smoothstep(0.24, 0.42, x)), f.z, smoothstep(0.58, 0.76, x)); }

void fragment() {
	vec2 p = UV * size;
	float g = fbm(p * 0.013); float fine = noise(p * 0.21); float mow = smoothstep(0.35, 0.65, abs(fract((p.x + p.y * 0.25) / 74.0) - 0.5) * 2.0);
	vec3 c = mix(vec3(0.050, 0.098, 0.092), vec3(0.078, 0.140, 0.112), g) * (0.92 + 0.12 * mow) * (0.96 + 0.08 * fine);
	c = mix(c, c * vec3(0.72, 0.80, 0.95), wet * 0.6);
	float lie = smoothstep(0.62 - white * 0.75, 0.86 - white * 0.6, g * 0.6 + fine * 0.18 + 0.2) * smoothstep(0.0, 0.12, white);
	c = mix(c, vec3(0.30, 0.37, 0.43) * (0.86 + 0.2 * g), lie * 0.72);
	// wind: short strokes that travel through their cell and fade at both ends
	float s = 0.0; float hot = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 grid = vec2(92.0, 52.0); vec2 q = p + vec2(float(k) * 46.0, float(k) * 26.0); vec2 id = floor(q / grid); vec2 mid = (id + 0.5) * grid - vec2(float(k) * 46.0, float(k) * 26.0);
		float r = h1(id + float(k) * 17.0); vec2 v = air(mid); float kt = length(v); vec2 d = v / max(kt, 0.01);
		float t = fract(TIME * (0.10 + kt * 0.012) + r * 7.0); vec2 at = mid + vec2(r - 0.5, h1(id.yx + 3.0) - 0.5) * vec2(30.0, 20.0) + d * (t - 0.5) * 60.0;
		vec2 e = p - at; float along = dot(e, d); float side = abs(dot(e, vec2(-d.y, d.x))); float len = 6.0 + min(kt, 45.0) * 0.55;
		float a = smoothstep(1.5, 0.3, side) * smoothstep(len, len * 0.2, abs(along - len * 0.3)) * sin(t * PI) * smoothstep(1.5, 6.0, kt);
		s = max(s, a * mix(0.26, 0.9, smoothstep(14.0, 34.0, kt))); hot = max(hot, a * smoothstep(20.0, 34.0, kt));
	}
	c = mix(c, mix(vec3(0.45, 0.66, 0.74), vec3(1.0, 0.62, 0.22), hot), s * 0.75);
	if (burst.w > 0.5) { float q = length(p - burst.xy) / burst.z; c = mix(c, vec3(0.85, 0.42, 0.16), smoothstep(0.03, 0.0, abs(q - 1.0)) * 0.55 * clamp(burst.w / 20.0, 0.0, 1.0)); }
	// fog, thickest where the sensors say so
	float y = clamp((p.y - rows.x) / (rows.y - rows.x), 0.0, 1.0); float f = mix(third(fog_n, UV.x), third(fog_s, UV.x), y);
	float veil = fbm(p * vec2(0.0065, 0.014) - wind * TIME * 0.0035 + 4.0) * 0.7 + fbm(p * 0.021 - wind * TIME * 0.006) * 0.3;
	c = mix(c, vec3(0.50, 0.58, 0.63), clamp(f * (0.35 + veil) * 0.62, 0.0, 0.62));
	vec2 e = UV * (1.0 - UV); c *= 0.80 + 0.20 * smoothstep(0.0, 0.05, min(e.x * 2.0, e.y));
	COLOR = vec4(c, 1.0);
}
