shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, depth_test_disabled;
// The ceiling. The sky already shows the clouds; this only hides solid things above the base by painting them with their surroundings.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable; uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable; uniform sampler2D noise : filter_linear, repeat_enable;
uniform float amount = 1.0; uniform float thick = 160.0; uniform vec3 haze = vec3(0.5); uniform float fog_beta = 0.0003; uniform float fog_top = 500.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r; if (z <= 0.0 || CAMERA_POSITION_WORLD.y > wp.y) discard;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0); vec3 q = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz; float up = q.y - wp.y; float n = texture(noise, q.xz / 5200.0).r;
	float a = smoothstep(-thick * 0.35, thick, up + (n - 0.5) * 160.0) * amount; if (a < 0.01) discard;
	// low over the horizon the sky is pure haze; higher up the blurred surroundings of a small aircraft are the cloud itself
	float ry = normalize(q - CAMERA_POSITION_WORLD).y; float hz = 1.0 - exp(-min(fog_top / max(ry, 0.0015), 160000.0) * fog_beta);
	ALBEDO = mix(textureLod(screen_tex, SCREEN_UV - vec2(0.0, 0.012), 4.5).rgb, haze, clamp(max(hz, smoothstep(0.10, 0.045, ry)), 0.0, 1.0)); ALPHA = a;
}
