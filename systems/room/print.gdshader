shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Labels, signs, paper and diagrams of the equipment room: one atlas. uv2.x = how glossy, uv2.y = 1: shines by itself (the exit sign).
global uniform float g_tower_y;      // height of the tower model above the ground
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D wear_map : filter_linear_mipmap, repeat_enable;
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l = vec3(0.0);
uniform vec3 room_l2 = vec3(0.0);
uniform vec3 lamp_l = vec3(0.0);
uniform float flash = 0.0;
uniform float shine = 0.0;
instance uniform vec3 level = vec3(1.0);
varying float wy;
varying vec3 at;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; at = VERTEX; }
void fragment() {
	vec3 t = texture(atlas, UV).rgb; vec3 w = texture(wear_map, at.xy * 2.3 + at.zz).rgb;
	vec3 q = max(COLOR.rgb, vec3(0.0)); vec3 b = vec3(2.0 * q.r * sqrt(q.r), 5.0 * q.g * q.g, 3.0 * q.b * q.b) * level;
	ALBEDO = t * 0.92 * mix(vec3(1.0), vec3(0.93, 0.90, 0.84), w.g * 0.6); ROUGHNESS = clamp(mix(0.80, 0.24, UV2.x) + (w.g - 0.5) * 0.2, 0.08, 1.0); SPECULAR = 0.45;
	IRRADIANCE = vec4(b.r * (sky_l + flash) + b.g * mix(room_l2, room_l, smoothstep(48.7, 50.0, wy - g_tower_y)) + b.b * lamp_l, 1.0);
	AO = clamp(dot(b, vec3(3.0)) + 0.25, 0.0, 1.0); AO_LIGHT_AFFECT = 0.0;
	EMISSION = UV2.y > 0.5 ? t * shine : vec3(0.0);
}
