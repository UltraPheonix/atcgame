shader_type spatial;
// What the ploughs pushed aside: a ridge of snow outside the edge lights, as high as the runway had snow. The mesh is a flat strip; it rises here.
render_mode diffuse_burley;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D prof : filter_linear, repeat_disable;
uniform vec3 rwy = vec3(-1700.0, 1700.0, -400.0);
uniform vec2 done = vec2(1e6, 0.0); // the ridge exists up to this x while a team is at work, and what it adds beyond the texture
varying vec3 wp; varying float hh;
float height(vec2 p, float across, float south) {
	float u = (p.x - rwy.x) / (rwy.y - rwy.x); float mm = textureLod(prof, vec2(clamp(u, 0.002, 0.998), 0.75), 0.0).z; if (p.x < done.x && done.y > 0.0) mm = max(mm, done.y);
	float n = textureLod(noise, p / 31.0, 1.0).r * 0.6 + textureLod(noise, p / 7.3, 0.0).r * 0.4; float peak = 1.05 * (1.0 - exp(-mm / 9.0)) * mix(0.55, 1.0, south) * smoothstep(0.0, 0.02, u) * smoothstep(1.0, 0.98, u);
	return peak * (0.45 + 0.95 * n) * pow(max(0.0, sin(across * 3.14159)), 0.8);
}
void vertex() {
	vec2 p = VERTEX.xz; float s = COLOR.r; hh = height(p, UV.y, s); float e = 0.8; float hx = height(p + vec2(e, 0.0), UV.y, s) - height(p - vec2(e, 0.0), UV.y, s), ha = height(p, UV.y + 0.08, s) - height(p, UV.y - 0.08, s);
	VERTEX.y = hh < 0.03 ? -0.4 : -0.06 + hh; NORMAL = normalize(vec3(-hx / (2.0 * e), 1.0, -ha / (0.16 * 5.0))); wp = VERTEX;
}
void fragment() {
	if (hh < 0.035) discard;
	vec4 near = texture(noise, wp.xz / 9.7), fine = texture(noise, wp.xz / 1.7); float dirt = smoothstep(0.55, 0.95, near.g * 0.6 + fine.r * 0.4) * 0.35;
	ALBEDO = mix(vec3(0.79, 0.83, 0.88) * (0.84 + 0.22 * fine.r), vec3(0.42, 0.41, 0.40), dirt); ROUGHNESS = 0.9; SPECULAR = 0.3;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz); n.xz += (vec2(fine.r, fine.b) - 0.5) * 0.5; NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
}
