shader_type spatial;
// Smoke, spray and fire. All motion happens here: the instance transform packs birth data, the CPU only writes a puff once.
// basis.x = velocity m/s, basis.y = (birth, life, seed), basis.z = (start size, end size, kind) ; kind 0 smoke, 1 spray, 2 fire. origin = position.
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, skip_vertex_transform;
uniform float now = 0.0;
varying vec2 q; varying float age; varying float seed; varying float kind; varying vec4 col;
float h21(vec2 p) { vec3 a = fract(vec3(p.xyx) * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	vec3 wind = INSTANCE_CUSTOM.xyz;      // when it was born
	vec3 vel = MODEL_MATRIX[0].xyz, b = MODEL_MATRIX[1].xyz, s = MODEL_MATRIX[2].xyz; vec3 pos = MODEL_MATRIX[3].xyz;
	float t = now - b.x; age = t / max(b.y, 0.001); seed = b.z; kind = s.z; col = COLOR; q = VERTEX.xy * 2.0;
	if (t < 0.0 || age >= 1.0) { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }
	else {
		float drag = kind > 1.5 ? 0.9 : 1.6; vec3 rel = vel - wind; pos += wind * t + rel * (1.0 - exp(-drag * t)) / drag;
		if (kind < 0.5) pos.y += 0.35 * t * (0.5 + seed); if (kind > 0.5 && kind < 1.5) pos.y = max(pos.y - 1.2 * t * t, 0.15); if (kind > 1.5) pos.y += 2.2 * t;
		float sz = mix(s.x, s.y, 1.0 - exp(-2.4 * age)) / (1.0 - exp(-2.4)); float a = seed * 6.28 + (seed - 0.5) * t * 0.6; vec2 v = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * sz;
		vec4 w = VIEW_MATRIX * vec4(pos, 1.0); w.xy += v; w.xyz *= 1.0 - min(0.3, sz * 0.25 / max(length(w.xyz), 0.1)); POSITION = PROJECTION_MATRIX * w; VERTEX = w.xyz;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
void fragment() {
	float r = length(q); if (r > 1.0) discard;
	float n = vn(q * 2.2 + seed * 40.0) * 0.6 + vn(q * 5.1 + seed * 91.0 + age) * 0.4; float shape = smoothstep(1.0, 0.25, r + (n - 0.5) * 0.75);
	float fadein = smoothstep(0.0, 0.06, age), out_ = 1.0 - smoothstep(0.25, 1.0, age);
	ALPHA = col.a * shape * fadein * out_; float lightness = 0.75 + 0.35 * (-q.y) + 0.25 * (n - 0.5);
	if (kind > 1.5) { vec3 f = mix(vec3(6.0, 3.2, 0.9), vec3(2.2, 0.35, 0.04), smoothstep(0.05, 0.7, age + (n - 0.5) * 0.5)); ALBEDO = vec3(0.0); EMISSION = f * col.r; ALPHA *= 0.9; }
	else ALBEDO = col.rgb * lightness;
	ROUGHNESS = 1.0;
}
