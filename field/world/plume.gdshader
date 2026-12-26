shader_type spatial;
// Sheets of thrown snow and spray, placed by the vertex stage from a flat grid (UV.x along the source, UV.y = time of flight, COLOR.r = layer).
// kind.x: 0 thrown snow (plough blade, brush, blower), 1 curtain under a spray boom, 2 jet from a nozzle along -Z.
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx, shadows_disabled;
global uniform float g_night;
instance uniform vec4 kind = vec4(0.0, 0.0, 10.0, 0.0);   // kind, amount 0..1, speed m/s, seed
instance uniform vec4 from = vec4(-3.0, 3.0, 0.0, 0.5);    // source x0, x1, z, y (jet: length, spread, drop, -)
instance uniform vec4 tint = vec4(0.86, 0.89, 0.93, 0.0);  // colour, own light
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
varying vec2 uv; varying float layer; varying float fly;
void vertex() {
	uv = UV; layer = COLOR.r; float v = UV.y, u = UV.x, sp = kind.z, am = kind.y; vec3 p; float wob = textureLod(noise, vec2(u * 0.6 + layer * 3.1, v * 0.45 - t * 1.1 + kind.w), 1.0).r - 0.5;
	if (kind.x < 0.5) {
		float s = v * 1.75; float k = 0.35 + 0.65 * u; float vx = sp * 0.62 * k * (0.75 + 0.5 * layer), vy = (2.0 + sp * 0.17) * (0.55 + 0.6 * k) * (0.7 + 0.6 * layer);
		p = vec3(mix(from.x, from.y, u) + vx * (1.0 - exp(-0.9 * s)) / 0.9, from.w + vy * s - 4.6 * s * s + wob * 1.3 * v, from.z + (u - 0.5) * 3.2 + sp * (s - (1.0 - exp(-1.5 * s)) / 1.5) + wob * 2.2 * v); p.y = max(p.y, 0.04 + 0.5 * v * layer); fly = p.y;
	} else if (kind.x < 1.5) p = vec3(mix(from.x, from.y, u) + wob * 0.3 * v, from.w * (1.0 - v * v), from.z + v * (0.5 + sp * 0.16) + layer * 0.5);
	else { float L = from.x * v, r = 0.03 + from.y * L; float a = layer * 6.2832 + 0.4; p = vec3(cos(a) * (u - 0.5) * 2.0 * r, sin(a) * (u - 0.5) * 2.0 * r - from.z * v * v, -L); }
	VERTEX = p; NORMAL = vec3(0.0, 1.0, 0.0);
	if (am < 0.004) VERTEX = vec3(0.0);
}
void fragment() {
	float am = kind.y; float v = uv.y; float a;
	if (kind.x < 0.5) {
		float n = texture(noise, vec2(uv.x * 0.55 + layer * 5.3 + kind.w, v * 0.42 - t * 1.05)).r * 0.55 + texture(noise, vec2(uv.x * 1.7 + layer * 2.7, v * 1.2 - t * 2.1)).r * 0.45; float solid = 1.0 - smoothstep(0.0, 0.85, v);
		a = smoothstep(0.72 - 0.62 * solid, 0.98 - 0.40 * solid, n) * smoothstep(0.0, 0.05, v) * (1.0 - smoothstep(0.55, 1.0, v)) * smoothstep(0.0, 0.12, uv.x) * smoothstep(1.0, 0.88, uv.x) * 0.85;
	} else if (kind.x < 1.5) { float n = texture(noise, vec2(uv.x * 9.0 + layer, v * 0.5 - t * 1.6)).r; float jets = 0.55 + 0.45 * cos((uv.x * (from.y - from.x)) * 6.2832); a = (0.20 + 0.45 * n) * mix(jets, 0.75, v) * (1.0 - v * 0.55) * smoothstep(0.0, 0.02, uv.x) * smoothstep(1.0, 0.98, uv.x); }
	else { float n = texture(noise, vec2(uv.x * 0.5 + layer * 3.0, v * 0.35 - t * 2.6)).r * 0.6 + texture(noise, vec2(uv.x * 1.3, v * 1.1 - t * 4.7 + layer)).r * 0.4; float c = 1.0 - abs(uv.x - 0.5) * 2.0; a = smoothstep(0.0, 0.7, c) * mix(0.85, 0.42, v) * smoothstep(0.12, 0.62, n + 0.25 * (1.0 - v)); }
	a *= am; if (a < 0.004) discard; ALBEDO = tint.rgb; ALPHA = clamp(a, 0.0, 0.95); EMISSION = tint.rgb * tint.a; ROUGHNESS = kind.x > 0.5 ? 0.35 : 1.0; SPECULAR = 0.2; BACKLIGHT = vec3(0.35);
}
