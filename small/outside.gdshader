shader_type spatial;
// Walls, roofs and metal of the small airport: the pattern of a photograph, the colour from small/room.gd, and what years of weather leave: streaks under the edges, dirt above the ground, moss on the shady side.
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D pic : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform float per = 1.0; uniform float blank = 1.0; uniform float rough = 0.8; uniform float metal = 0.0; uniform float aged = 0.5;
uniform float lit = 0.0;                 // the light behind a window in the evening
uniform float ground = 0.0;              // the height of the ground in the world
global uniform float g_wetness;
varying vec3 w; varying vec3 nw;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; nw = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; }
void fragment() {
	vec3 c = mix(texture(pic, UV * per).rgb, vec3(1.0), blank) * tint; float wall = 1.0 - smoothstep(0.3, 0.7, abs(nw.y)); float along = w.x + w.z;
	float big = texture(noise, vec2(along, w.y) / 23.0).r, run = texture(noise, vec2(along / 1.9, w.y / 31.0)).r, fine = texture(noise, vec2(along, w.y) / 3.1).g;
	c *= 1.0 + (big - 0.5) * 0.35 * aged;
	c *= 1.0 - aged * wall * 0.45 * smoothstep(0.50, 0.85, run * 0.75 + big * 0.35);                       // rain runs down
	float low = exp(-max(w.y - ground, 0.0) / (0.35 + 0.5 * fine)); c = mix(c, c * vec3(0.52, 0.47, 0.36), aged * wall * low * 0.8);
	ALBEDO = c * (1.0 - 0.25 * g_wetness); ROUGHNESS = clamp(rough + (big - 0.5) * 0.2 - 0.35 * g_wetness, 0.05, 1.0); METALLIC = metal; SPECULAR = 0.4;
	if (lit > 0.001 && metal < 0.01 && rough < 0.06) {                             // panes only: every room has its own lamp, and a few are dark
		float room = fract(sin(floor(along / 4.1) * 91.7) * 437.5); EMISSION = vec3(1.0, 0.72, 0.42) * lit * (room < 0.22 ? 0.05 : 0.75 + 0.6 * room) * (0.55 + 0.45 * smoothstep(0.3, 2.9, w.y - ground));
	}
	if (blank < 0.5) { NORMAL_MAP = texture(relief, UV * per).rgb; NORMAL_MAP_DEPTH = 0.8; }
}
