shader_type spatial;
// Everything in the small room. SKY says how much of the sky a spot sees (worked out by tools/make_small.py): from a picture for the room, at the corners for the small things. It dims the light of the sky only, never the sun or the lamp.
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D pic : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sky_map : filter_linear_mipmap, hint_default_white;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 per = vec2(1.0);            // pictures in a metre
uniform float turn = 0.0;                // 1 = the grain runs the other way
uniform float rough = 0.6; uniform float metal = 0.0; uniform float deep = 1.0; uniform float worn = 0.25;
uniform float mapped = 0.0;              // 1: the room, 0: a thing with its light at the corners
uniform float blank = 1.0;               // 1 = no picture, only the tint
uniform float here = 1.0;                // for things without light of their own: how much of the sky their place sees
uniform float gain = 4.2;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	vec2 u = turn > 0.5 ? UV.yx * per : UV * per; vec3 c = mix(texture(pic, u).rgb, vec3(1.0), blank) * tint;
	float n = texture(noise, at.xz * 0.7 + at.y * 0.31).r; c *= 1.0 + (n - 0.5) * worn;
	float s = mapped > 0.5 ? texture(sky_map, UV2).r : sqrt(COLOR.r); s *= s * here;
	ALBEDO = c; ROUGHNESS = clamp(rough * (1.0 + (n - 0.5) * 0.35), 0.04, 1.0); METALLIC = metal; SPECULAR = 0.45;
	if (blank < 0.5) { NORMAL_MAP = texture(relief, u).rgb; NORMAL_MAP_DEPTH = deep; }
	AO = 1.0 - exp(-s * gain); AO_LIGHT_AFFECT = 0.0;
}
