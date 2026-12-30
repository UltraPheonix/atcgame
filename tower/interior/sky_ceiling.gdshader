shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Stretched light ceiling over the deck: eight sheets of white cloth with lamps behind them that follow the sky outside. Even and calm by day, never blown out,
// warm on the side of the sun in the evening, deep blue behind the fibre stars at night with the room's light on its rim.
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room = vec3(0.0);
uniform vec3 warm = vec3(1.0, 0.58, 0.32);
uniform float dusk = 0.0;
uniform float night = 0.0;
uniform float side = -1.0;      // where the sun is: -1 west, 1 east
uniform float flash = 0.0;
varying vec3 wp;
void vertex() { wp = VERTEX; }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 p = wp.xz; vec2 q = abs(p); float r = clamp(max(max(q.x, q.y), (q.x + q.y) * 0.7071) / 2.98, 0.0, 1.0);
	float l = dot(sky_l, vec3(0.2126, 0.7152, 0.0722)); vec3 cool = mix(sky_l, vec3(l) * vec3(0.90, 1.0, 1.10), 0.6) / max(l, 0.001);
	// brightest where the lamps sit behind the cloth, falling off to the frame; a soft second ring where the sheets are held
	float lit = mix(0.44, 0.24, smoothstep(0.10, 1.0, r)) * (1.0 - 0.06 * exp(-pow((r - 0.55) * 16.0, 2.0))) * smoothstep(1.02, 0.93, r);
	vec3 day = cool * lit * clamp(l * 1.05, 0.0, 1.15);
	float w = clamp(0.5 + 0.5 * p.x * side / 2.9, 0.0, 1.0); day = mix(day, warm * l * lit * (0.5 + 1.5 * w * w), clamp(dusk * 0.85 * w, 0.0, 1.0));
	vec3 dark = vec3(0.0030, 0.0052, 0.0125) * (1.25 - 0.5 * r);
	vec3 c = mix(day, dark, smoothstep(0.55, 0.98, night)) + room * mix(0.015, 0.10, smoothstep(0.55, 1.0, r)) + vec3(flash * 0.3);
	// the seams of the eight sheets, and the weave from near by
	float a = atan(p.y, p.x) + 0.3926991; float k = abs(fract(a / 0.7853982) - 0.5); float gap = (0.5 - k) * 0.7853982 * max(length(p), 0.05); float px = fwidth(gap) + 0.0006;
	c *= mix(0.55, 1.0, smoothstep(0.003, 0.003 + px, gap)) * mix(0.80, 1.0, smoothstep(0.0, 0.07, gap)) * (1.0 + 0.02 * (h2(floor(p * 420.0)) - 0.5) * smoothstep(0.004, 0.001, fwidth(p.x)));
	ALBEDO = c;
}
