shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Everything solid in the equipment room and all panel bodies, in one material: uv2.x says which row of the table a surface belongs to (systems/room/materials.gd).
// Baked light in the vertex colours works like in tower/surf_in.gdshader: r = daylight, g = ceiling lamps, b = emergency or desk lamps, stored as square roots. a = 1 - wear at the edges.
global uniform float g_tower_y;      // height of the tower model above the ground
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;     // colour, roughness
uniform sampler2DArray tex_n : filter_linear_mipmap_anisotropic, repeat_enable;                   // normal: x in a, y in g
uniform sampler2D wear_map : filter_linear_mipmap, repeat_enable;                                 // r chips, g smudges, b dust
uniform vec4 look[80];              // tint (linear), roughness factor
uniform vec4 form[80];              // metallic, bump, repeats per metre, layer
uniform vec4 use[80];               // chips down to metal, polish, smudges, -
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l = vec3(0.0);
uniform vec3 room_l2 = vec3(0.0);
uniform vec3 lamp_l = vec3(0.0);
uniform float flash = 0.0;
uniform float spec = 0.5;
instance uniform vec3 level = vec3(1.0);
varying float wy;
varying flat int k;
varying vec3 at;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; k = clamp(int(UV2.x * 80.0), 0, 79); at = VERTEX; }
void fragment() {
	vec4 l = look[k]; vec4 f = form[k]; vec4 u = use[k];
	vec3 uv = vec3(UV * f.z, f.w); vec4 t = texture(tex_a, uv); vec4 n = texture(tex_n, uv);
	vec3 w = texture(wear_map, UV * 1.7 + at.zx * 0.31).rgb; float broad = texture(wear_map, UV * 0.37 + at.xy * 0.11).g;
	vec3 c = t.rgb * l.rgb; float rough = t.a * l.a + (broad - 0.5) * 0.22 * u.z; float metal = f.x;
	c *= 1.0 + (broad - 0.5) * 0.10 * u.z;
	float edge = 1.0 - COLOR.a;
	float chip = smoothstep(0.30, 0.42, edge * (0.42 + 0.75 * w.r) - 0.22 + 0.30 * w.r * edge) * u.x;
	c = mix(c, vec3(0.40, 0.40, 0.41), chip); metal = mix(metal, 0.92, chip); rough = mix(rough, 0.42, chip);
	float pol = edge * (0.4 + 0.6 * broad) * u.y; c = mix(c, c * 1.30 + 0.012, pol); rough = mix(rough, rough * 0.65, pol);
	// the eye gets used to the room: daylight is lifted most where there is little of it
	vec3 q = max(COLOR.rgb, vec3(0.0));
	vec3 b = vec3(2.0 * q.r * sqrt(q.r), 5.0 * q.g * q.g, 3.0 * q.b * q.b) * level;
	ALBEDO = c;
	vec2 nn = (vec2(n.a, n.g) * 2.0 - 1.0) * f.y;
	NORMAL_MAP = vec3(nn * 0.5 + 0.5, 1.0); NORMAL_MAP_DEPTH = 1.0;
	METALLIC = metal; SPECULAR = spec; ROUGHNESS = clamp(rough, 0.05, 1.0);
	vec3 e = b.r * (sky_l + flash) + b.g * mix(room_l2, room_l, smoothstep(48.7, 50.0, wy - g_tower_y)) + b.b * lamp_l;
	IRRADIANCE = vec4(e, 1.0);
	AO = mix(1.0, clamp(dot(b, vec3(3.0)) + 0.25, 0.0, 1.0), 1.0 - metal * 0.5); AO_LIGHT_AFFECT = 0.0;
}
