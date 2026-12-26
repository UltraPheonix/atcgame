shader_type spatial;
render_mode cull_disabled, world_vertex_coords, alpha_to_coverage, specular_disabled;
// Impostor trees and woodland edges (atlas from tools/make_world_trees.py). One quad each, turned to the viewer (or to the light in shadow passes).
#include "res://world/land_common.gdshaderinc"
global uniform float g_wetness;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap, repeat_disable;
global uniform float snow_cover;
uniform float sway = 0.0;
varying flat vec3 v_r;
varying flat vec3 v_f;
varying flat vec4 v_c;
varying float v_h;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float w = length(MODEL_MATRIX[0].xyz); float h = length(MODEL_MATRIX[1].xyz);
	vec3 f = PROJECTION_MATRIX[3][3] > 0.5 ? INV_VIEW_MATRIX[2].xyz : CAMERA_POSITION_WORLD - o; f.y = 0.0; f = normalize(f + vec3(1e-5, 0.0, 0.0)); vec3 r = vec3(f.z, 0.0, -f.x);
	vec2 q = UV; float kind = INSTANCE_CUSTOM.x; float fl = INSTANCE_CUSTOM.w > 0.5 ? 1.0 - q.x : q.x;
	float bend = sin(sway * (1.3 + INSTANCE_CUSTOM.z) + INSTANCE_CUSTOM.z * 40.0) * 0.010 * (1.0 - q.y) * (1.0 - q.y);
	VERTEX = o + r * (q.x - 0.5 + bend) * w + vec3(0.0, 1.0 - q.y, 0.0) * h; NORMAL = f;
	if (kind < 7.5) { float c = mod(kind, 4.0); UV = vec2(0.25 * (c + 0.004 + fl * 0.992), 0.25 * (floor(kind / 4.0) + 0.004 + q.y * 0.994)); }
	else { float k = kind - 8.0; UV = vec2(0.5 * (mod(k, 2.0) + 0.002 + fl * 0.996), 0.5 + (341.0 / 2048.0) * (floor(k / 2.0) + 0.006 + q.y * 0.99)); }
	v_r = INSTANCE_CUSTOM.w > 0.5 ? -r : r; v_f = f; v_c = INSTANCE_CUSTOM; v_h = 1.0 - q.y; v_sun = cloud_shade(o.xz);
}

void fragment() {
	vec4 c = texture(atlas, UV); vec3 n = texture(atlas_n, UV).xyz * 2.0 - 1.0;
	vec2 dx = dFdx(UV) * 2048.0, dy = dFdy(UV) * 2048.0; float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy)) + 1e-6));
	ALPHA = clamp(c.a * (1.0 + mip * 0.30), 0.0, 1.0); ALPHA_SCISSOR_THRESHOLD = 0.42; ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * vec2(2048.0);
	vec3 nw = normalize(v_r * n.x + vec3(0.0, n.y, 0.0) + v_f * n.z);
	vec3 col = c.rgb * (0.82 + 0.36 * v_c.y); col = mix(col, col * vec3(1.12, 1.0, 0.84), v_c.z * 0.6);
	col = mix(col, vec3(0.80, 0.84, 0.90), snow_cover * smoothstep(0.05, 0.75, n.y + 0.25) * 0.85); col *= 1.0 - 0.25 * g_wetness;
	ALBEDO = col; NORMAL = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? nw : nw, 0.0)).xyz); ROUGHNESS = 0.95; AO = 0.45 + 0.55 * smoothstep(0.0, 0.7, v_h); AO_LIGHT_AFFECT = 0.55;
}

void light() {
	float nl = dot(NORMAL, LIGHT); float wrap = clamp((nl + 0.35) / 1.35, 0.0, 1.0); float thru = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * 0.55 * clamp(0.5 - nl * 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += (vec3(wrap * wrap * 0.35 + wrap * 0.60) + thru * vec3(1.15, 1.05, 0.55)) * (LIGHT_IS_DIRECTIONAL ? mix(1.0, ATTENUATION, 0.85) : ATTENUATION) * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0);
}
