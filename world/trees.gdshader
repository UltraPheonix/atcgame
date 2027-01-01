shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;
// Impostor trees and woodland edges (atlas from tools/make_world_trees.py). One quad each, turned to the viewer (or to the light in shadow passes).
#include "res://world/land_common.gdshaderinc"
global uniform float g_wetness;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap, repeat_disable;
global uniform float snow_cover;
uniform float sway = 0.0;
uniform float round_off = 0.0;   // 1: whoever stands nearer to the hills (the small airport) would see the straight tops of the cards on the ridges
varying flat vec3 v_r;
varying flat vec3 v_f;
varying flat vec4 v_c;
varying float v_h;
varying vec3 v_s;        // woodland cards: metres along / card height, card length / card height, pointed (conifers) or round

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float w = length(MODEL_MATRIX[0].xyz); float h = length(MODEL_MATRIX[1].xyz);
	vec3 f = PROJECTION_MATRIX[3][3] > 0.5 ? INV_VIEW_MATRIX[2].xyz : CAMERA_POSITION_WORLD - o; f.y = 0.0; f = normalize(f + vec3(1e-5, 0.0, 0.0)); vec3 r = vec3(f.z, 0.0, -f.x);
	vec2 q = UV; float kind = INSTANCE_CUSTOM.x; float fl = INSTANCE_CUSTOM.w > 0.5 ? 1.0 - q.x : q.x;
	float bend = sin(sway * (1.3 + INSTANCE_CUSTOM.z) + INSTANCE_CUSTOM.z * 40.0) * 0.010 * (1.0 - q.y) * (1.0 - q.y);
	VERTEX = o + r * (q.x - 0.5 + bend) * w + vec3(0.0, 1.0 - q.y, 0.0) * h; NORMAL = f;
	if (kind < 7.5) { float c = mod(kind, 4.0); UV = vec2(0.25 * (c + 0.004 + fl * 0.992), 0.25 * (floor(kind / 4.0) + 0.004 + q.y * 0.994)); }
	else { float k = kind - 8.0; UV = vec2(0.5 * (mod(k, 2.0) + 0.002 + fl * 0.996), 0.5 + (341.0 / 2048.0) * (floor(k / 2.0) + 0.006 + q.y * 0.99)); }
	v_s = kind < 7.5 ? vec3(0.0) : vec3(q.x * w / h, w / h, kind > 11.5 ? 2.0 : 1.0);
	v_r = INSTANCE_CUSTOM.w > 0.5 ? -r : r; v_f = f; v_c = INSTANCE_CUSTOM; v_h = 1.0 - q.y; v_sun = cloud_shade(o.xz);
}

void fragment() {
	// a card only a few pixels high must not borrow from its neighbours in the atlas: that made far woods look like rows of bricks
	vec2 gx = dFdx(UV), gy = dFdy(UV); float gl = max(length(gx), length(gy)) * 2048.0; float lim = min(1.0, 14.0 / max(gl, 1e-4)); gx *= lim; gy *= lim;
	vec4 c = textureGrad(atlas, UV, gx, gy);
	vec2 dx = gx * 2048.0, dy = gy * 2048.0; float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy)) + 1e-6));
	ALPHA = clamp(c.a * (1.0 + mip * 0.30), 0.0, 1.0); ALPHA_SCISSOR_THRESHOLD = 0.42;      // no second smoothing of the edges (alpha_to_coverage): 1.3 ms of every picture on an M4 Max, and no difference to be seen
	float crown = 1.0;
	if (v_s.z > 0.5) { // woodland seen from afar: every crown keeps its own height, rounding and tone when the leaves are too small to draw
		float far = smoothstep(1.0, 2.6, mip); float w = v_s.x / (v_s.z > 1.5 ? 0.26 : 0.44) + v_c.z * 61.0; float id = floor(w); float r = fract(sin(id * 12.9898 + v_c.z * 78.2) * 43758.5453); float f = abs(fract(w) * 2.0 - 1.0);
		float top = v_s.z > 1.5 ? (0.70 + 0.30 * r) * (1.0 - 0.42 * f) : (0.70 + 0.26 * r) * (0.66 + 0.34 * sqrt(max(1.0 - f * f, 0.0)));
		float side = min(v_s.x, v_s.y - v_s.x); top = min(mix(1.0, top, far), 0.38 + 1.35 * sqrt(max(side, 0.0))); top *= mix(1.0, 0.52 + 0.48 * sqrt(max(sin(3.14159 * v_s.x / max(v_s.y, 1e-3)), 0.0)), round_off);
		ALPHA *= clamp((top - v_h) / max(fwidth(v_h), 1e-4) + 0.5, 0.0, 1.0); crown = mix(1.0, (0.74 + 0.52 * r) * (0.72 + 0.42 * smoothstep(-0.45, 0.0, v_h - top)), far);
	}
	if (ALPHA < 0.42) discard;      // the engine would do that at the end: most of a card is air, and nothing below is needed for it
	vec3 n = textureGrad(atlas_n, UV, gx, gy).xyz * 2.0 - 1.0; vec3 nw = normalize(v_r * n.x + vec3(0.0, n.y, 0.0) + v_f * n.z);
	vec3 col = c.rgb * (0.82 + 0.36 * v_c.y) * crown; col = mix(col, col * vec3(1.12, 1.0, 0.84), v_c.z * 0.6);
	col = mix(col, vec3(0.80, 0.84, 0.90), snow_cover * smoothstep(0.05, 0.75, n.y + 0.25) * 0.85); col *= 1.0 - 0.25 * g_wetness;
	ALBEDO = col; NORMAL = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? nw : nw, 0.0)).xyz); ROUGHNESS = 0.95; AO = 0.45 + 0.55 * smoothstep(0.0, 0.7, v_h); AO_LIGHT_AFFECT = 0.55;
}

void light() {
	float nl = dot(NORMAL, LIGHT); float wrap = clamp((nl + 0.35) / 1.35, 0.0, 1.0); float thru = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * 0.55 * clamp(0.5 - nl * 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += (vec3(wrap * wrap * 0.35 + wrap * 0.60) + thru * vec3(1.15, 1.05, 0.55)) * (LIGHT_IS_DIRECTIONAL ? mix(1.0, ATTENUATION, 0.85) : ATTENUATION) * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0);
}
