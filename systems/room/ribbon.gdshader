shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;
// Paper ribbons on the air grille: they fly while the fan runs and hang down when it stops. uv.x = way along the ribbon.
uniform float blow = 1.0;
uniform float clock = 0.0;
uniform vec3 room_l2 = vec3(0.0);
uniform vec3 lamp_l = vec3(0.0);
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
void vertex() {
	float u = UV.x; float s = VERTEX.x * 13.0; float len = 0.18; float root = 0.55; vec3 p = VERTEX; p.z -= u * len; float a = mix(1.5, 0.20 + 0.10 * sin(clock * 3.1 + s), blow);
	float wave = blow * (0.016 * sin(u * 9.0 - clock * 17.0 + s) + 0.010 * sin(u * 15.0 - clock * 29.0 + s * 2.0)) * u;
	p.z += u * len * cos(a) + 0.004 * u; p.y += -u * len * sin(a) + wave; p.x += blow * 0.012 * u * sin(clock * 5.0 + s * 3.0 - u * 4.0); VERTEX = p; NORMAL = normalize(vec3(0.0, cos(a), sin(a)));
}
void fragment() { vec3 q = COLOR.rgb; ALBEDO = vec3(0.80, 0.16, 0.10); ROUGHNESS = 0.8; IRRADIANCE = vec4(2.0 * q.r * sqrt(q.r) * sky_l + 5.0 * q.g * q.g * room_l2 + 3.0 * q.b * q.b * lamp_l, 1.0); }
