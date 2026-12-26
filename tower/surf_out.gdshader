shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Exterior surfaces of the tower: normal sky light, baked occlusion in vertex colour r, wet when it rains.
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float bump = 1.0;
uniform float spec = 0.5;
uniform vec3 glow = vec3(0.0);
uniform float glow_tex = 0.0;
global uniform float g_wetness;
varying vec3 wn;
void vertex() { wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; }
void fragment() {
	vec2 uv = UV * uv_scale;
	vec4 t = texture(tex_a, uv);
	float wet = g_wetness * clamp(wn.y * 0.8 + 0.35, 0.0, 1.0);
	ALBEDO = t.rgb * tint.rgb * mix(1.0, 0.62, wet * (1.0 - metal));
	NORMAL_MAP = texture(tex_n, uv).rgb;
	NORMAL_MAP_DEPTH = bump * (1.0 - wet * 0.6);
	METALLIC = metal;
	SPECULAR = spec;
	ROUGHNESS = clamp(mix(t.a * rough, 0.18, wet * 0.75), 0.04, 1.0);
	AO = clamp(COLOR.r * COLOR.r * 1.25, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = glow * mix(vec3(1.0), t.rgb, glow_tex);
}
