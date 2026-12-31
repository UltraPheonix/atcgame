shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// The snowy range behind the land, 31 to 42 km from the tower (tools/make_world_range.py). Its pictures lie along the horizon: across = direction, down = distance.
#include "res://world/land_common.gdshaderinc"
#include "res://world/murk.gdshaderinc"
global uniform float snow_cover;
global uniform float g_wetness;
uniform sampler2D range_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;      // alpha = snow
uniform sampler2D range_n : filter_linear_mipmap_anisotropic, repeat_disable;                    // slopes to the east and south
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec4 ceiling = vec4(0.5, 0.5, 0.5, 9000.0);   // as on the land: summits vanish into the cloud deck
const vec2 AZ = vec2(-93.0, 24.0), FROM = vec2(31150.0, 42500.0);
varying vec3 wp;

void vertex() { wp = VERTEX; }

void fragment() {
	v_sun = cloud_shade(wp.xz);
	vec2 uv = vec2((degrees(atan(wp.x, -wp.z)) - AZ.x) / (AZ.y - AZ.x), (length(wp.xz) - FROM.x) / (FROM.y - FROM.x));
	vec4 c = texture(range_a, uv); vec2 s = texture(range_n, uv).rg * 2.0 - 1.0; vec3 nw = normalize(vec3(s.x, sqrt(max(0.05, 1.0 - dot(s, s))), s.y));
	float r = texture(detail, wp.xz / 310.0).b * nw.y + texture(detail, wp.xy / 310.0).b * (1.0 - nw.y); float steep = smoothstep(0.12, 0.40, 1.0 - nw.y);      // what binoculars find on it
	vec3 col = c.rgb * mix(1.0, 0.72 + 0.56 * r, steep * (1.0 - 0.6 * c.a)); float snow = max(c.a, clamp(snow_cover * 1.6, 0.0, 1.0) * smoothstep(0.35, 0.65, nw.y));
	col = mix(col, vec3(0.78, 0.84, 0.92) * (0.95 + 0.10 * r), max(snow - c.a, 0.0));
	ALBEDO = col * (1.0 - 0.34 * g_wetness * (1.0 - snow)); NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz); ROUGHNESS = 0.95; SPECULAR = 0.25;
	EMISSION = murk(wp, CAMERA_POSITION_WORLD);
	float inc = smoothstep(-40.0, 110.0, wp.y - ceiling.w + (r - 0.5) * 150.0); if (inc > 0.0) { ALBEDO *= 1.0 - inc; SPECULAR *= 1.0 - inc; EMISSION = mix(EMISSION, ceiling.rgb, inc); }
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0); DIFFUSE_LIGHT += vec3(nl) * ATTENUATION * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0);
}
