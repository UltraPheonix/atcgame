shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// The bay and the open sea. Slopes come from a baked wind-sea spectrum sampled at four scales; whatever the pixel can no longer resolve turns into roughness, so it never sparkles or crawls far away.
#include "res://world/land_common.gdshaderinc"
global uniform float g_night;
global uniform vec2 g_wind;
uniform sampler2D waves : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sea_map : filter_linear_mipmap, repeat_disable; // depth, shore distance, shelter over 32 km
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;             // seconds, wrapped by world.gd
uniform vec2 wind_dir = vec2(1.0, 0.0);   // turns slowly, like waves do
uniform vec2 way = vec2(0.0);             // wind_dir added up over the seconds
uniform float wind_ms = 5.0;       // smoothed, no gusts
uniform float rain = 0.0;
uniform vec3 deep_color = vec3(0.010, 0.034, 0.042);
uniform vec3 shallow_color = vec3(0.050, 0.120, 0.105);
varying vec3 wp;

void vertex() { wp = VERTEX; }

vec2 slope(vec2 p, float tile, float speed, float ang, float px, inout float lost, float w) {
	float c = cos(ang), s = sin(ang); vec2 d = vec2(wind_dir.x * c - wind_dir.y * s, wind_dir.x * s + wind_dir.y * c); vec2 n = vec2(-d.y, d.x);
	vec2 q = vec2(dot(p, d) - speed * t, dot(p, n)) / tile; vec3 h = texture(waves, q).rgb;
	vec2 g = (h.rg - 0.5) / 0.16; float gone = smoothstep(-2.5, 4.5, log2(px * 512.0 / tile) - 2.0); lost += w * w * gone; g *= 1.0 - gone * 0.6;
	return (d * g.x + n * g.y) * w;
}

void fragment() {
	v_sun = cloud_shade(wp.xz);      // per pixel: the triangles are far too big for the edge of a cloud
	vec2 p = wp.xz; vec3 toc = CAMERA_POSITION_WORLD - wp; float dist = length(toc); vec3 V = toc / dist;
	vec4 mp = vec4(1.0, 1.0, 0.0, 0.0); if (max(abs(p.x), abs(p.y)) < 16000.0) mp = textureLod(sea_map, p / 32000.0 + 0.5, 0.0);
	float shelter = mp.b * 0.62; float W = wind_ms * (1.0 - shelter * 0.45);
	float var = 0.0022 + 0.0046 * W;                                      // Cox-Munk mean square slope
	float px = max(length(dFdx(p)), length(dFdy(p))); float lost = 0.0; vec2 s = vec2(0.0);
	// the speeds are such that every wave has gone a whole number of pictures when t starts again (7200 s)
	s += slope(p, 47.0, 4.19722, 0.0, px, lost, 0.62); s += slope(p, 113.0, 6.99972, 0.42, px, lost, 0.50); s += slope(p + 77.0, 19.0, 2.20083, -0.55, px, lost, 0.45); s += slope(p, 410.0, 12.01528, -0.2, px, lost, 0.40);
	float amp = sqrt(var); s *= amp;
	// cat's paws: patches of rougher and smoother water drift with the wind and keep the surface from looking uniform
	vec2 dr = way * 2.0; float patch_n = texture(detail, (p * vec2(1.0, 1.0) - dr) / 2600.0).g * 0.6 + texture(detail, (p - dr * 1.6) / 930.0 + 0.4).g * 0.4;
	float slick = smoothstep(0.62, 0.36, patch_n); float rough = mix(1.0, 0.45, slick * mix(0.8, 0.45, clamp(W / 11.0, 0.0, 1.0))); s *= mix(1.0, rough, 0.7);
	float unres = var * clamp(lost + 0.10, 0.0, 1.0) * rough * rough + rain * 0.004;
	// near grazing angles only the faces turned towards the viewer are seen
	vec2 vh = normalize(V.xz + 1e-6); float gz = 1.0 - clamp(V.y * 3.0, 0.0, 1.0); vec2 tilt = vh * sqrt(unres) * 0.85 * gz;
	vec3 n = normalize(vec3(-s.x + tilt.x, 1.0, -s.y + tilt.y));
	float cosv = clamp(dot(n, V), 0.0, 1.0);
	float depth = mp.r * mp.r * 40.0; float shore_d = mp.g * 400.0;
	vec3 body = mix(shallow_color, deep_color, smoothstep(0.2, 9.0, depth)); body *= 1.0 + (patch_n - 0.5) * 0.35;
	// foam: breaking line along the shore, whitecaps in a fresh breeze
	float fn = texture(detail, (p - dr * 0.5) / 23.0).r; float fn2 = texture(detail, (p + dr * 0.3) / 71.0).r; float swell = 0.5 + 0.5 * sin(shore_d * 0.16 + t * 0.549779 + fn2 * 7.0);
	float surf = smoothstep(26.0 + 16.0 * swell * (1.0 - shelter), 0.0, shore_d + (fn - 0.5) * 22.0) * step(shore_d, 60.0); surf *= mix(0.95, 0.35, shelter) * (0.45 + 0.55 * swell);
	float capn = texture(waves, (p - way * 3.4) / vec2(61.0, 53.0)).b * 0.6 + texture(waves, (p - way * 2.3 + 31.0) / 137.0).b * 0.4;
	float th = mix(0.86, 0.60, clamp((W - 5.0) / 11.0, 0.0, 1.0)); float caps = smoothstep(th, th + 0.08, capn) * smoothstep(4.5, 9.0, W); caps = mix(caps, 0.05 * smoothstep(6.0, 14.0, W), smoothstep(4.0, 22.0, px));
	float foam = clamp(surf + caps * 0.75, 0.0, 1.0) * (0.55 + 0.45 * fn);
	ALBEDO = mix(body, vec3(0.62, 0.66, 0.68), foam); NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(clamp(sqrt(sqrt(2.0 * unres + 0.0002)), 0.06, 0.62), 0.9, foam); SPECULAR = mix(0.36, 0.1, foam); METALLIC = 0.0;
}

void light() {
	float shade = LIGHT_IS_DIRECTIONAL ? v_sun : 1.0; vec3 L = LIGHT_COLOR * ATTENUATION * shade; float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += nl * L / PI;
	vec3 H = normalize(LIGHT + VIEW); float nh = clamp(dot(NORMAL, H), 0.0, 1.0); float nv = max(dot(NORMAL, VIEW), 0.02); float lh = clamp(dot(LIGHT, H), 0.0, 1.0);
	float a = max(ROUGHNESS * ROUGHNESS, 0.004); float a2 = a * a; float q = nh * nh * (a2 - 1.0) + 1.0; float D = a2 / (PI * q * q); float k = a * 0.5; float G = 0.25 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k));
	float F = 0.02 + 0.98 * pow(1.0 - lh, 5.0);
	SPECULAR_LIGHT += min(D * G * F * nl / PI * PI, 60.0) * L / PI * SPECULAR_AMOUNT;
}
