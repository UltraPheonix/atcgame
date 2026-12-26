shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;
// Hundreds of small network lights in one draw. uv.x = machine (0..31), uv.y = colour number + a random phase.
uniform float on[32];               // 0 = off, 1 = running, 2 = starting up, 3 = broken
uniform float clock = 0.0;
uniform float bright = 1.0;
varying flat int who;
varying flat float seed;
varying flat int col;
void vertex() { who = clamp(int(UV.x * 32.0), 0, 31); col = int(floor(UV.y)); seed = fract(UV.y) + float(who) * 0.137; }
float h(float x) { return fract(sin(x * 127.1) * 43758.5453); }
void fragment() {
	float s = on[who]; vec3 c = col == 0 ? vec3(0.08, 1.0, 0.25) : (col == 1 ? vec3(1.0, 0.42, 0.03) : vec3(0.12, 0.45, 1.0));
	// traffic comes in bursts: a slow envelope for each light and quick flicker inside it
	float slow = h(floor(clock * 1.3 + seed * 17.0) + seed * 91.0); float fast = h(floor(clock * (9.0 + seed * 9.0)) + seed * 37.0);
	float v = col == 2 ? 1.0 : step(slow * 0.85, fast) * 0.9 + 0.1;
	if (s < 0.5) v = 0.0; else if (s > 2.5) v = col == 1 ? 1.0 : 0.0; else if (s > 1.5) v = col == 1 ? step(0.5, fract(clock * 1.5)) : step(fract(clock * 0.35), seed * 0.7) * 0.0 + step(0.92, h(floor(clock * 6.0) + seed * 5.0));
	ALBEDO = mix(c * 0.05 + 0.02, c * 3.2, v) * mix(1.0, bright, v);
}
