shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, specular_schlick_ggx, diffuse_burley;
// Everything printed, engraved or written on switches and plates, the soft shadow a control throws on its plate, and the glass of the needle instruments.
// One mesh for one thing: uv2.x says what each piece is, uv2.y which moving part it sticks to. Letters come from assets/switchgear/letters.png (distance to the edge).
global uniform float g_tower_y;      // height of the tower model above the ground
uniform sampler2D letters : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l = vec3(0.0);
uniform vec3 room_l2 = vec3(0.0);
uniform vec3 lamp_l = vec3(0.0);
uniform float flash = 0.0;
instance uniform vec3 level = vec3(0.45, 0.45, 0.2);
instance uniform vec4 q1 = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 t1 = vec4(0.0);
instance uniform vec4 q2 = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 t2 = vec4(0.0);
instance uniform vec4 back = vec4(0.0);                    // light that shines through the ink from behind (tiles, lit legends)
varying flat int mode;
varying float wy;
vec3 turn(vec4 q, vec3 v) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
void vertex() {
	mode = int(UV2.x * 8.0); int part = int(UV2.y * 4.0);
	if (part == 1) { VERTEX = turn(q1, VERTEX) + t1.xyz; NORMAL = turn(q1, NORMAL); }
	else if (part == 2) { VERTEX = turn(q2, VERTEX) + t2.xyz; NORMAL = turn(q2, NORMAL); }
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	vec3 e = level.x * (sky_l + flash) + level.y * mix(room_l2, room_l, smoothstep(48.4, 50.0, wy - g_tower_y)) + level.z * lamp_l;
	float a = 0.0; vec3 c = COLOR.rgb; float shine = 1.0;
	if (mode <= 1) {
		float s = texture(letters, UV).r; vec2 px = fwidth(UV) * vec2(textureSize(letters, 0));
		float soft = max(0.035 * max(px.x, px.y), 0.012);          // 14 px in the picture run from black to white
		float far = clamp((max(px.x, px.y) - 1.5) * 0.030, 0.0, 0.15) * (1.0 - smoothstep(0.05, 0.4, COLOR.g));          // far away, dark letters on a light plate look thinner than light ones on a dark plate
		a = smoothstep(0.5 - soft - far, 0.5 + soft - far, s);
		if (mode == 1) {                                           // engraved: the upper wall lies in shadow, the lower one catches the light
			float up = texture(letters, UV - vec2(0.0, 1.1 / 1024.0)).r - texture(letters, UV + vec2(0.0, 1.1 / 1024.0)).r; float near = clamp(1.0 - 0.6 * max(px.x, px.y), 0.0, 1.0);
			float wall = (1.0 - smoothstep(0.5, 0.62, s)) * near; c *= 1.0 + clamp(up * 9.0, -1.0, 0.6) * wall * 0.75;
		}
		shine = 0.4;
	} else if (mode == 2) {                                        // shadow round something that stands here: uv in cm, colour = half width, half height, corner (dm), strength
		vec2 q = abs(UV) - COLOR.rg * 10.0 + COLOR.b * 10.0; float dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - COLOR.b * 10.0;
		a = COLOR.a * (exp(-max(dist, 0.0) * 3.4) * 0.75 + exp(-max(dist, 0.0) * 14.0) * 0.25); c = vec3(0.0); shine = 0.0;
	} else if (mode == 3) { vec2 q = (1.0 - abs(UV)) / max(fwidth(UV), vec2(0.0001)); a = clamp(min(q.x, q.y) + 0.5, 0.0, 1.0) * COLOR.a; }
	else if (mode == 4) { float r = length(UV); a = clamp((1.0 - r) / max(fwidth(r), 0.0001) + 0.5, 0.0, 1.0) * COLOR.a; }
	else {                                                         // glass: only what it reflects
		float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0); a = 0.035 + 0.6 * f; c = vec3(0.0); shine = 1.0 / a;
	}
	ALBEDO = c * a; METALLIC = 0.0; ROUGHNESS = mode == 5 ? 0.04 : 0.6; SPECULAR = 0.5 * a * shine;
	IRRADIANCE = vec4(e, 1.0); AO = clamp(dot(level, vec3(1.2)) + 0.2, 0.0, 1.0);
	EMISSION = (mode <= 1 || mode == 3) ? back.rgb * back.a * c * a : vec3(0.0);
	ALPHA = a;
}
