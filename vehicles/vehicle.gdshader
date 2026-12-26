shader_type spatial;
/** Every ground vehicle. Vertex COLOR.r = material (tools/make_vehicles.py), .g occlusion / decal row / tint, .ba = decal uv. UV = (z, y), UV2.x = x at rest. */
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
instance uniform vec3 paint : source_color = vec3(0.86, 0.62, 0.06);
instance uniform vec3 trim : source_color = vec3(0.06, 0.07, 0.08);
instance uniform vec3 beacon_col : source_color = vec3(1.0, 0.45, 0.04);
instance uniform vec4 lamp = vec4(0.0); // headlights, tail and brake, beacon flash, cab light
instance uniform float wear = 0.35;
instance uniform float belt_run = 0.0;
uniform sampler2D decals : filter_linear_mipmap_anisotropic, repeat_disable;
global uniform float g_night; global uniform float g_wetness;
varying flat int mat; varying vec3 rest; varying vec3 wn;
float h31(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vn(vec3 x) { vec3 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y), mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z); }
void vertex() { mat = int(COLOR.r * 255.0 + 0.5); rest = vec3(UV2.x, UV.y, UV.x); wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	vec3 a = paint; float r = 0.34, m = 0.0, sp = 0.5; vec3 e = vec3(0.0); float cc = 0.0; float px = max(fwidth(rest.z) + fwidth(rest.x) + fwidth(rest.y), 1e-4); bool dirty = true;
	if (mat == 0) { cc = 0.6; }
	else if (mat == 1) a = trim;
	else if (mat == 2) { a = vec3(0.035); r = 0.6; }
	else if (mat == 3) { a = vec3(0.028); r = 0.85; sp = 0.3; }
	else if (mat == 4) { a = vec3(0.012, 0.016, 0.018); r = 0.05; sp = 0.9; e = vec3(1.0, 0.86, 0.66) * lamp.w * 0.10; dirty = false; }
	else if (mat == 5) { a = vec3(0.60, 0.61, 0.62); r = 0.42; m = 0.75; }
	else if (mat == 6) { a = vec3(0.75); r = 0.12; e = vec3(1.0, 0.94, 0.82) * lamp.x * 5.0; dirty = false; }
	else if (mat == 7) { a = vec3(0.35, 0.01, 0.01); r = 0.2; e = vec3(1.0, 0.03, 0.02) * lamp.y * 2.2; dirty = false; }
	else if (mat == 8) { a = beacon_col * 0.5; r = 0.15; e = beacon_col * lamp.z * 9.0; dirty = false; }
	else if (mat == 9) { a = vec3(0.05, 0.05, 0.055); r = 0.9; }
	else if (mat == 10) { float s = abs(fract((rest.x + rest.y) * 2.6) - 0.5) * 2.0; float w = px * 5.2; a = mix(vec3(0.80, 0.55, 0.02), vec3(0.02), mix(smoothstep(0.5 - w, 0.5 + w, s), 0.5, clamp(w * 0.8 - 0.4, 0.0, 1.0))); r = 0.45; }
	else if (mat == 11) { a = vec3(0.90, 0.18, 0.02); r = 0.5; }
	else if (mat == 12) { float k = COLOR.g * 7.99; a = k < 1.5 ? vec3(0.02, 0.022, 0.03) : k < 3.0 ? vec3(0.045, 0.06, 0.12) : k < 4.0 ? vec3(0.20, 0.03, 0.03) : k < 5.0 ? vec3(0.09, 0.09, 0.095) : k < 6.0 ? vec3(0.03, 0.10, 0.09) : k < 7.0 ? vec3(0.22, 0.15, 0.08) : vec3(0.35, 0.36, 0.38); r = 0.55; }
	else if (mat == 13) { a = vec3(0.46, 0.47, 0.48); r = 0.35; m = 0.6; }
	else if (mat == 14) { a = vec3(0.80, 0.81, 0.80); r = 0.32; cc = 0.4; }
	else if (mat == 15) { int row = int(COLOR.g * 25.5 + 0.5); vec2 uv = vec2(COLOR.b, (float(row) + 0.03 + COLOR.a * 0.94) / 16.0); float t = texture(decals, uv).r;
		if (t < 0.45) discard;
		if (row == 0) { a = vec3(0.9, 0.55, 0.05); e = vec3(1.0, 0.55, 0.05) * (0.5 + 1.8 * g_night); } else a = row == 1 || row == 6 ? vec3(0.86) : (row == 7 ? vec3(0.45, 0.03, 0.02) : trim); r = 0.4; }
	else if (mat == 16) { float f = sin(rest.z * 9.0) * sin(rest.x * 7.0 + rest.y * 3.0); a = paint * vec3(0.32, 0.36, 0.42) * (0.9 + 0.12 * f); r = 0.8; }
	else if (mat == 17) { a = vec3(0.42, 0.25, 0.17); r = 0.6; }
	else if (mat == 18) { float s = smoothstep(px, -px, abs(rest.y - 1.12) - 0.030) + smoothstep(px, -px, abs(rest.y - 1.27) - 0.022); a = mix(vec3(0.55, 0.80, 0.03), vec3(0.75, 0.76, 0.78), min(s, 1.0)); e = a * 0.03; r = 0.7; }
	else if (mat == 19) { a = vec3(0.025, 0.032, 0.06); r = 0.85; }
	else if (mat == 20) { vec2 q = floor(vec2(rest.z, rest.y - 0.65) / 0.15); a = mod(q.x + q.y, 2.0) < 0.5 ? vec3(0.80, 0.55, 0.02) : vec3(0.02); r = 0.4; }
	else if (mat == 21) { a = vec3(0.60, 0.25, 0.01); r = 0.25; e = vec3(1.0, 0.42, 0.03) * lamp.y * 0.35; dirty = false; }
	else if (mat == 22) { a = vec3(0.35, 0.12, 0.02); e = vec3(1.0, 0.40, 0.05) * (0.4 + 2.2 * g_night); dirty = false; }
	else if (mat == 23) { float s = abs(fract(rest.y * 22.0 + (abs(NORMAL.y) > 0.8 ? rest.z * 22.0 : 0.0)) - 0.5) * 2.0; a = vec3(mix(0.05, 0.015, mix(s, 0.5, clamp(px * 30.0, 0.0, 1.0)))); r = 0.7; }
	else if (mat == 24) { float s = abs(fract(rest.z * 3.0 + belt_run) - 0.5) * 2.0; a = vec3(0.03) * (0.8 + 0.5 * smoothstep(0.85, 0.95, s)); r = 0.8; }
	if (dirty) {
		float n = vn(rest * 2.3 + wear * 40.0) * 0.6 + vn(rest * 9.0) * 0.4; float low = smoothstep(1.3, 0.2, rest.y); float d = clamp(low * 0.55 + n * 0.5 - 0.35, 0.0, 1.0) * wear * 1.3;
		a = mix(a, vec3(0.10, 0.088, 0.072), d); r = mix(r, 0.8, d); cc *= 1.0 - d; float sh = smoothstep(0.0, 0.9, rest.y); a *= mix(0.72, 1.0, sh);
	}
	float wet = g_wetness * smoothstep(0.2, 0.9, wn.y); r = mix(r, 0.12, wet * 0.7);
	ALBEDO = a; ROUGHNESS = r; METALLIC = m; SPECULAR = sp; EMISSION = e; CLEARCOAT = cc; CLEARCOAT_ROUGHNESS = 0.12;
}
