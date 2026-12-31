shader_type spatial;
// Snow on taxiways, aprons, shoulders and roads, drawn as an extra pass over the airfield's own pavement and paint. Taxi lanes are ploughed and
// salted all day: they stay dark in the middle, with wet edges and a ridge along each side.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley;
global uniform vec2 g_wind; global uniform vec3 g_blown;
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int kind = 1;            // as in pavement.gdshader: 1 taxiway, 2 apron, 3 shoulder, 4 road, 5 paving
uniform float cover = 0.0;       // 0 bare .. 1 nothing but white
uniform float dry_snow = 0.0;
uniform vec4 along[5];           // taxiways that run east-west: z, x from, x to
uniform vec4 across[12];         // and north-south: x, z from, z to
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; NORMAL = vec3(0.0, 1.0, 0.0); }
float bell(float x) { return exp(-x * x); }
void fragment() {
	vec2 p = wp.xz; vec4 mid = texture(noise, p.yx / 173.0 + 0.31), near = texture(noise, p / 23.7), fine = texture(noise, p / 3.1);
	vec2 dx = dFdx(p), dy = dFdy(p); float px = max(max(length(vec2(dx.x, dy.x)), length(vec2(dx.y, dy.y))), 1e-4);
	vec2 wd = length(g_wind) > 0.3 ? normalize(g_wind) : vec2(1.0, 0.0); vec2 q = vec2(dot(p, wd), dot(p, vec2(-wd.y, wd.x)));
	float blown = texture(noise, vec2(q.x / 90.0, q.y / 8.0)).r; float n = mix(0.42 * mid.r + 0.33 * near.r + 0.25 * fine.r, blown, 0.4);
	float used = 0.0, ridge = 0.0, d = 1e3;
	if (kind == 1 || kind == 2 || kind == 3) {
		for (int i = 0; i < 5; i++) if (p.x > along[i].y - 12.0 && p.x < along[i].z + 12.0) d = min(d, abs(p.y - along[i].x));
		for (int i = 0; i < 12; i++) if (p.y > across[i].y - 12.0 && p.y < across[i].z + 12.0) d = min(d, abs(p.x - across[i].x));
		d += (near.r - 0.5) * 2.5 + (mid.r - 0.5) * 3.0; used = smoothstep(10.5, 6.0, d) * 0.55 + 0.45 * bell((d - 3.0) / 1.6) + 0.20 * bell(d / 0.8); ridge = bell((d - 11.0) / 1.7);
	} else if (kind == 4) used = 0.62 + 0.25 * near.r;
	else used = 0.25 + 0.3 * near.r;
	if (kind == 2) { float worn = smoothstep(0.35, 0.8, mid.r * 0.7 + near.r * 0.3); used = max(used, 0.62 * worn * smoothstep(-60.0, -30.0, p.y)); float ruts = texture(noise, vec2(p.x / 5.0, p.y / 170.0)).r; used = max(used, 0.55 * smoothstep(0.52, 0.8, ruts)); }
	float k = cover * 1.25 * (kind == 3 ? 1.3 : 1.0) + ridge * 0.6 * cover - used * (1.05 - 0.35 * smoothstep(0.7, 1.0, cover)); float cov = smoothstep(n * 0.8 - 0.10, n * 0.8 + 0.20, k) * smoothstep(0.02, 0.10, cover);
	vec3 white = mix(vec3(0.80, 0.84, 0.89), vec3(0.56, 0.57, 0.58), clamp(used * 1.1 - ridge * 0.3, 0.0, 0.75) * smoothstep(0.2, 0.7, near.g * 0.5 + fine.r * 0.5)) * (0.86 + 0.20 * near.r);
	float wet = cover * (1.0 - cov) * 0.42 * smoothstep(0.0, 0.4, used + ridge); float a = cov * 0.96;
	float v = length(g_wind); float s1 = dry_snow > 0.01 ? texture(noise, vec2((q.x - g_blown.z * 1.15) / 150.0, q.y / 11.0)).r * texture(noise, vec2((q.x - g_blown.z * 0.85) / 57.0, q.y / 4.5 + 0.3)).r : 0.0; float sn = smoothstep(0.24, 0.62, s1) * smoothstep(3.0, 9.0, v) * dry_snow * 0.35;
	vec4 s = vec4(vec3(0.010) * wet, wet); s = vec4(s.rgb * (1.0 - a) + white * a, s.a * (1.0 - a) + a); s = vec4(s.rgb * (1.0 - sn) + vec3(0.80, 0.84, 0.89) * sn, s.a * (1.0 - sn) + sn);
	if (s.a < 0.004) discard;
	float bk = 1.0 - smoothstep(0.02, 0.10, px); vec2 slope = vec2(texture(noise, (p + vec2(0.06, 0.0)) / 3.1).r - fine.r, texture(noise, (p + vec2(0.0, 0.06)) / 3.1).r - fine.r) * bk;
	ALBEDO = s.rgb / s.a; ALPHA = s.a; ROUGHNESS = mix(0.22, 0.88, clamp(a / max(s.a, 0.01), 0.0, 1.0)); SPECULAR = 0.35; NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x * 1.6 * cov, 1.0, -slope.y * 1.6 * cov)), 0.0)).xyz);
}
