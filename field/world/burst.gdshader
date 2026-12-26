shader_type spatial;
// A microburst: a shaft of rain that falls out of the cloud (kind 0) and the ring of dust or spray it pushes out over the grass (kind 1).
// Flat grids; UV.x runs round, UV.y runs up the shaft or over the roll of the ring, COLOR.r = layer.
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform int kind = 0;
uniform vec3 at = vec3(0.0);        // x, radius of the shaft, z
uniform vec4 ring = vec4(100.0, 40.0, 0.0, 0.0);   // radius, height, strength, how wet
uniform float power = 0.0;
uniform float top = 900.0;
uniform float t = 0.0;
uniform vec3 light = vec3(0.4);
uniform vec3 sun = vec3(0.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
varying vec2 uv; varying float layer; varying vec3 wp; varying vec3 nn; varying float r01;
void vertex() {
	uv = UV; layer = COLOR.r; float a = UV.x * 6.28318; vec3 d = vec3(cos(a), 0.0, sin(a)); vec3 p; nn = d;
	if (kind == 0) {
		float h = UV.y * UV.y; float y = h * top; float wob = textureLod(noise, vec2(UV.x * 2.0 + layer, 0.3 + t * 0.004), 2.0).r - 0.5; float R = at.y * (0.42 + 0.62 * layer + 0.35 * wob); R *= 1.0 + 0.85 * exp(-y / 55.0) + 0.55 * h; p = vec3(at.x, 0.0, at.z) + d * R + vec3(0.0, y - 1.0, 0.0); r01 = h;
	} else {
		float wob = textureLod(noise, vec2(UV.x * 5.0 + layer * 0.7, t * 0.012), 1.0).r - 0.5; float big = textureLod(noise, vec2(UV.x * 1.0 + 0.4, 0.7), 3.0).r; float H = ring.y * (0.55 + 0.9 * big + 0.7 * wob) * (0.7 + 0.5 * layer); float R = ring.x * (0.94 + 0.12 * big) + wob * 40.0; float s = UV.y;
		float ang = mix(-0.1, 3.0, s); p = vec3(at.x, 0.0, at.z) + d * (R - H * 0.9 + cos(ang) * H * (0.9 + 0.3 * layer)) + vec3(0.0, max(sin(ang), 0.0) * H, 0.0); nn = normalize(d * cos(ang) + vec3(0.0, sin(ang), 0.0)); r01 = s;
	}
	wp = p; VERTEX = p; NORMAL = nn; if (power < 0.01) VERTEX = vec3(0.0);
}
void fragment() {
	vec3 V = normalize(CAMERA_POSITION_WORLD - wp); float a; vec3 c;
	if (kind == 0) {
		float limb = abs(dot(normalize(vec3(V.x, 0.0, V.z)), nn)); float circ = at.y * 6.28 * (0.42 + 0.62 * layer); float y = wp.y;
		float n = texture(noise, vec2(uv.x * floor(circ / 260.0), y / 900.0 + t * 0.030 + layer * 0.37)).r * 0.5 + texture(noise, vec2(uv.x * floor(circ / 90.0), y / 420.0 + t * 0.075 + layer * 0.71)).r * 0.5; float shaft = texture(noise, vec2(uv.x * 3.0 + layer * 0.3, 0.2 + t * 0.002)).r;
		a = smoothstep(0.18, 0.85, n * 0.75 + shaft * 0.45) * smoothstep(0.02, 0.55, limb) * (0.42 + 0.3 * smoothstep(0.35, 0.0, r01)) * smoothstep(1.0, 0.65, r01) * smoothstep(-1.0, 12.0, y);
		c = light * mix(0.40, 0.78, n) * mix(0.85, 1.12, smoothstep(300.0, 0.0, y));
	} else {
		float arc = ring.x * 6.28; float n = texture(noise, vec2(uv.x * floor(arc / 190.0), uv.y * 0.55 - t * 0.045 + layer * 0.31)).r * 0.55 + texture(noise, vec2(uv.x * floor(arc / 60.0), uv.y * 1.4 - t * 0.10 + layer * 0.77)).r * 0.45;
		float gap = texture(noise, vec2(uv.x * 3.0, 0.45 + t * 0.003)).r; a = smoothstep(0.24 + 0.30 * uv.y, 0.86, n + 0.22 * gap) * smoothstep(1.0, 0.55, uv.y) * smoothstep(0.0, 0.06, uv.y) * ring.z * 0.72 * smoothstep(0.05, 0.4, abs(dot(V, nn)));
		vec3 dust = vec3(0.60, 0.50, 0.37), spray = vec3(0.80, 0.83, 0.86); float lit = clamp(dot(nn, sun_dir) * 0.6 + 0.4, 0.0, 1.0); c = mix(dust, spray, ring.w) * (light * (0.85 + 0.35 * n) + sun * lit * 0.55);
	}
	a *= power; if (a < 0.004) discard; ALBEDO = c; ALPHA = min(a, 0.92);
}
