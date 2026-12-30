shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Interior surfaces. Ambient light is baked per vertex (see tools/make_tower.py) in three parts which are mixed here at runtime:
// r = daylight through the windows, g = ceiling lights, b = desk lamps. Stored as square roots.
global uniform float g_tower_y;      // height of the tower model above the ground
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0);
uniform float rough = 1.0;          // multiplies the roughness in tex_a.a
uniform float metal = 0.0;
uniform float bump = 1.0;
uniform float spec = 0.5;
uniform vec3 glow = vec3(0.0);      // emission colour
uniform float glow_tex = 0.0;       // 1 = emission follows the texture
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l = vec3(0.0);     // cab
uniform vec3 room_l2 = vec3(0.0);    // radar room and stair
uniform vec3 lamp_l = vec3(0.0);
uniform float flash = 0.0;          // lightning
instance uniform vec3 level = vec3(1.0);   // movable things carry only occlusion; this is how much of each light reaches them
varying float wy;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	vec2 uv = UV * uv_scale;
	vec4 t = texture(tex_a, uv);
	// the eye gets used to the room: daylight is lifted most where there is little of it
	// (and right under a lamp it closes down: bright spots are compressed)
	vec3 k = max(COLOR.rgb, vec3(0.0)); // edges can extrapolate below zero
	vec3 b = vec3(2.0 * k.r * sqrt(k.r), 5.0 * k.g * k.g / (1.0 + 2.2 * k.g * k.g), 3.0 * k.b * k.b) * level;
	ALBEDO = t.rgb * tint.rgb;
	NORMAL_MAP = texture(tex_n, uv).rgb;
	NORMAL_MAP_DEPTH = bump;
	METALLIC = metal;
	SPECULAR = spec;
	ROUGHNESS = clamp(t.a * rough, 0.04, 1.0);
	vec3 e = b.r * (sky_l + flash) + b.g * mix(room_l2, room_l, smoothstep(48.4, 50.0, wy - g_tower_y)) + b.b * lamp_l;
	IRRADIANCE = vec4(e, 1.0);
	// reflections fade where little light arrives, otherwise corners under the desks would shine; the baked light itself is dark there already
	AO = 1.0; SPECULAR = spec * mix(smoothstep(0.0, 0.05, max(e.r, max(e.g, e.b))), 1.0, metal * 0.5);
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = glow * mix(vec3(1.0), t.rgb, glow_tex);
}
