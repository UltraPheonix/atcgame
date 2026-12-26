shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Stretched light ceiling over the deck: a soft copy of the sky outside. Bright by day, warm in the west at sunset, dark blue behind the fibre stars at night.
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room = vec3(0.0);
uniform vec3 warm = vec3(1.0, 0.55, 0.30);
uniform float dusk = 0.0;
uniform float night = 0.0;
uniform float side = -1.0;      // where the sun is: -1 west, 1 east
uniform float flash = 0.0;
varying vec3 wp;
void vertex() { wp = VERTEX; }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return n2(p) * 0.5 + n2(p * 2.1 + 7.0) * 0.27 + n2(p * 4.3 + 3.0) * 0.15 + n2(p * 8.9) * 0.08; }
void fragment() {
	vec2 p = wp.xz; float r = max(max(abs(p.x), abs(p.y)), (abs(p.x) + abs(p.y)) * 0.7071) / 2.98;
	float edge = smoothstep(1.0, 0.72, r) * 0.30 + 0.70;
	float cl = smoothstep(0.42, 0.72, fbm(p * 0.55 + vec2(TIME * 0.004, 0.0)));
	vec3 day = sky_l * mix(vec3(0.62, 0.80, 1.0), vec3(1.05), cl) * 0.72;
	float w = clamp(0.5 + 0.5 * p.x * side / 2.9, 0.0, 1.0);
	day = mix(day, sky_l * mix(vec3(0.62, 0.55, 0.80), warm * 1.5, w * w) * 0.9, dusk * 0.8);
	vec3 dark = vec3(0.0035, 0.0055, 0.013) * (0.7 + 0.6 * cl);
	// seams of the eight stretched panels
	float a = atan(p.y, p.x) + 0.3926991; float k = abs(fract(a / 0.7853982) - 0.5); float seam = smoothstep(0.0, 0.012 / max(length(p), 0.05), (0.5 - k) * 0.7853982);
	ALBEDO = (mix(day, dark, smoothstep(0.55, 0.98, night)) * edge + room * 0.05 + vec3(flash * 0.3)) * mix(0.35, 1.0, seam);
}
