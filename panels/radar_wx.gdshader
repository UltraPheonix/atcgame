shader_type canvas_item;
// Precipitation as a terminal radar shows it: six flat, muted intensity levels with a light stipple on alternate ones.
uniform sampler2D noise : repeat_enable, filter_linear;
uniform vec2 centre_nm;      // map position of the middle of this rect (east, north)
uniform vec2 half_nm;        // half its size in nm
uniform vec2 drift;          // nm the weather has moved
uniform float rate = 0.5;    // 0..1 how much of it there is
uniform float bright = 0.6;
uniform vec4 cell = vec4(0.0); // storm cell: east, north, radius nm, strength
uniform vec4 cells[24];      // endless play: every shower and the whole line of a front, the same way
uniform int cell_count = 0;
uniform float around = 0.0;  // endless play: the rain over the field ends about this many nm away, 0 = it rains everywhere
uniform float px = 4.0;      // stipple size, pixels
void fragment() {
	vec2 nm = centre_nm + vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0) * half_nm;
	vec2 q = nm - drift;
	// radar cells are blocky: snap to 0.35 nm
	q = floor(q / 0.35) * 0.35;
	float n = texture(noise, q / 61.0).r * 0.62 + texture(noise, q / 23.0 + 0.37).r * 0.28 + texture(noise, q / 9.0 + 0.71).r * 0.10;
	float v = smoothstep(0.62 - rate * 0.42, 1.02 - rate * 0.30, n) * (0.55 + rate * 0.6);
	if (around > 0.0) v *= smoothstep(1.35, 0.55, length(nm) / around + (n - 0.5) * 0.8);
	for (int i = 0; i < cell_count; i++) { float d = length(floor(nm / 0.35) * 0.35 - cells[i].xy) / max(cells[i].z, 0.1); if (d < 1.7) v = max(v, cells[i].w * (1.0 - smoothstep(0.10, 1.15, d + (n - 0.5) * 1.1))); }
	if (cell.w > 0.0) { float d = length(floor(nm / 0.35) * 0.35 - cell.xy) / max(cell.z, 0.1); v = max(v, cell.w * (1.0 - smoothstep(0.15, 1.15, d + (n - 0.5) * 0.9))); }
	float lv = floor(clamp(v, 0.0, 0.999) * 7.0);
	vec3 cols[7] = vec3[](vec3(0.0), vec3(0.055, 0.105, 0.135), vec3(0.075, 0.150, 0.185), vec3(0.11, 0.185, 0.19), vec3(0.235, 0.215, 0.095), vec3(0.32, 0.235, 0.09), vec3(0.40, 0.17, 0.10));
	vec3 c = cols[int(lv)];
	vec2 g = floor(FRAGCOORD.xy / px);
	if (int(lv) % 2 == 0 && lv > 0.5 && mod(g.x + g.y * 2.0, 5.0) < 0.5) c *= 1.5;
	COLOR = vec4(c * bright * 1.5, lv < 0.5 ? 0.0 : 1.0);
}
