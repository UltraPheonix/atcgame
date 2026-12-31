shader_type spatial;
// basis.x = velocity m/s, basis.y = (birth, life, seed), basis.z = (start size, end size, kind); kind 0 steam, 1 drops, 2 snow dust, 3 smoke, 4 flash.
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, skip_vertex_transform;
uniform float now = 0.0;
varying vec2 q; varying float age; varying float seed; varying flat float kind; varying vec4 col; varying vec2 stretch;
float h21(vec2 p) { vec3 a = fract(vec3(p.xyx) * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	vec3 wind = INSTANCE_CUSTOM.xyz;      // when it was born
	vec3 vel = MODEL_MATRIX[0].xyz, b = MODEL_MATRIX[1].xyz, s = MODEL_MATRIX[2].xyz; vec3 pos = MODEL_MATRIX[3].xyz;
	float t = now - b.x; age = t / max(b.y, 0.001); seed = b.z; kind = s.z; col = COLOR; q = VERTEX.xy * 2.0;
	if (t < 0.0 || age >= 1.0) { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }
	else {
		float drag = kind > 1.5 && kind < 2.5 ? 1.35 : (kind > 0.5 && kind < 1.5 ? 0.7 : 1.1); vec3 rel = vel - wind; pos += wind * t + rel * (1.0 - exp(-drag * t)) / drag;
		if (kind < 0.5) pos.y += (0.9 + 0.8 * seed) * t; else if (kind < 1.5) pos.y -= 3.4 * t * t; else if (kind < 2.5) pos.y -= 0.55 * t * t * (0.6 + seed); else if (kind < 3.5) pos.y += 0.6 * t; pos.y = max(pos.y, 0.12 * s.x);
		float sz = mix(s.x, s.y, 1.0 - exp(-2.4 * age)) / (1.0 - exp(-2.4)); float a = seed * 6.28 + (seed - 0.5) * t * 0.5; vec2 v = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * sz;
		vec4 w = VIEW_MATRIX * vec4(pos, 1.0); w.xy += v; w.xyz *= 1.0 - min(0.3, sz * 0.25 / max(length(w.xyz), 0.1)); POSITION = PROJECTION_MATRIX * w; VERTEX = w.xyz;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
void fragment() {
	float r = length(q); if (r > 1.0) discard;
	if (kind > 3.5) { float f = exp(-r * r * 9.0) * (1.0 - age); ALBEDO = vec3(0.0); EMISSION = col.rgb * f * 30.0; ALPHA = clamp(f * 2.0, 0.0, 1.0); }
	else {
		float n = vn(q * 2.4 + seed * 40.0 + age * 0.7) * 0.55 + vn(q * 6.3 + seed * 91.0 - age) * 0.45; float shape = smoothstep(1.0, 0.15, r + (n - 0.5) * 0.95); if (kind > 0.5 && kind < 1.5) shape *= smoothstep(0.42, 0.62, vn(q * 15.0 + seed * 23.0) * 0.6 + n * 0.45);
		ALPHA = col.a * shape * smoothstep(0.0, 0.05, age) * pow(1.0 - age, 1.3); ALBEDO = col.rgb * (0.80 + 0.30 * n - 0.12 * q.y);
	}
	ROUGHNESS = 1.0;
}
