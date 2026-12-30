// Depth on flat faces: joints, ribs, window reveals, uneven sheets, streaks and dirt at the foot. One include for the terminal, the sheds, the tower, the town
// and everything on wheels. Lengths in metres; px = metres on the wall per pixel. Every detail fades out before it gets smaller than two pixels.
#ifndef RELIEF
#define RELIEF
float rl_hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float rl_noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(rl_hash(i), rl_hash(i + vec2(1.0, 0.0)), f.x), mix(rl_hash(i + vec2(0.0, 1.0)), rl_hash(i + vec2(1.0, 1.0)), f.x), f.y); }
float rl_fade(float size, float px) { return 1.0 - smoothstep(size * 0.35, size * 1.1, px); }
// distance to the nearest line of a grid with this pitch, signed
float rl_near(float x, float pitch) { return mod(x + pitch * 0.5, pitch) - pitch * 0.5; }
// share of a pixel covered by lines of width w at that pitch: stays right when the lines get thin
float rl_line(float x, float pitch, float w, float px) { float d = abs(rl_near(x, pitch)); float c = clamp(min(d + px * 0.5, w * 0.5) - max(d - px * 0.5, -w * 0.5), 0.0, px) / px; return mix(c, w / pitch, smoothstep(pitch * 0.3, pitch * 0.9, px)); }
// slope of a V joint of width w: the two edges catch the light on opposite sides
float rl_joint(float x, float pitch, float w, float px) { float d = rl_near(x, pitch); return -sign(d) * smoothstep(w, w * 0.4, abs(d)) * smoothstep(0.0, w * 0.2, abs(d)) * rl_fade(w * 2.2, px); }
// slope of trapezoid ribs, pitch p, flanks a quarter of it wide
float rl_ribs(float x, float p, float steep, float px) { float a = fract(x / p); return steep * (smoothstep(0.075, 0.026, abs(a - 0.10)) - smoothstep(0.075, 0.026, abs(a - 0.52))) * rl_fade(p, px); }
// thin sheets are never flat: every one hangs a little differently and bellies out a little. id = number of the sheet, f = place on it 0..1
vec2 rl_sheet(vec2 id, vec2 f, float much, float px_of_sheet) { return ((vec2(rl_hash(id), rl_hash(id + 31.0)) - 0.5) * 1.4 + (f - 0.5) * 1.8) * much * (1.0 - smoothstep(0.12, 0.45, px_of_sheet)); }
// water carries dirt down from every ledge: v0 = metres below the ledge above, reach = how far it runs. 0..1
float rl_streak(float u, float v0, float reach, float seed) { float n = rl_noise(vec2(u * 7.0, seed * 17.0 + v0 * 0.35)) * 0.6 + rl_noise(vec2(u * 23.0, seed * 5.0 + v0 * 0.15)) * 0.4; float far = reach * (0.35 + 1.1 * rl_noise(vec2(u * 3.1, seed * 9.0 + 2.0))); return smoothstep(0.42, 0.78, n) * smoothstep(far, 0.0, v0) * smoothstep(-0.02, 0.08, v0); }
// splashed and dusty near the ground, 0..1
float rl_foot(float y, float u) { return smoothstep(1.7, 0.0, y + rl_noise(vec2(u * 0.9, y * 1.3)) * 0.9 - 0.2); }
// A hole in the wall with something flat at the bottom of it. q = place from the middle of the hole, half_ = half its size, r = line of sight (along, up, into the wall), deep = depth.
// Gives: x = 1 where one looks past the reveal at the back, yz = where on the back, w = light left there (less in the corners and under the head)
vec4 rl_hole(vec2 q, vec2 half_, vec3 r, float deep) { vec2 b = q + r.xy / max(r.z, 0.08) * deep; vec2 e = half_ - abs(b); float in_ = step(0.0, min(e.x, e.y)); float dim = smoothstep(-0.02, deep * 1.6, half_.y - b.y) * 0.45 + 0.55; dim *= 0.72 + 0.28 * smoothstep(0.0, deep, half_.x - abs(b.x)); return vec4(in_, b, dim); }
vec3 rl_bend(vec3 n, vec3 tu, vec3 tv, vec2 slope) { return normalize(n - tu * slope.x - tv * slope.y); }
#endif
