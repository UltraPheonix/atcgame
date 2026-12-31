shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Every switch, button and lamp body. The vertex says what it is made of (uv2.x), which moving part it belongs to (uv2.y), how open it lies (colour r)
// and where paint wears off (colour g); see tools/make_switchgear.py. Room light comes in the same three baked parts as in tower/surf_in.gdshader.
global uniform float g_tower_y;      // height of the tower model above the ground
#include "res://tower/screens.gdshaderinc"
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;     // r grain, g scratches, b smudges, a chips. 5 cm
uniform sampler2D normals : filter_linear_mipmap_anisotropic, repeat_enable;    // rg moulded or painted surface, ba brushed metal
uniform vec4 base[32];              // colour (linear), roughness
uniform vec4 prop[32];              // metallic, grain, wear: + bare metal shows, - polished by hands, bump (negative = brushed)
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l = vec3(0.0);
uniform vec3 room_l2 = vec3(0.0);
uniform vec3 lamp_l = vec3(0.0);
uniform float flash = 0.0;
instance uniform vec3 level = vec3(0.45, 0.45, 0.2);       // how much daylight, ceiling light and lamp light arrives here
instance uniform vec4 tint = vec4(0.5, 0.5, 0.5, 0.0);     // linear colour of the cap, cover or plate; a = which scratches
instance uniform vec4 lit = vec4(0.0);                     // light from inside: colour, strength
instance uniform vec4 q1 = vec4(0.0, 0.0, 0.0, 1.0);       // where the two moving parts are now: turn, then shift
instance uniform vec4 t1 = vec4(0.0);
instance uniform vec4 q2 = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 t2 = vec4(0.0);
instance uniform float hot = 0.0;                          // the player points at it
instance uniform float age = 0.5;
instance uniform float dull = 0.0;                         // 1 = a matt key: no lamp is mirrored over its letters
varying flat int kind;
varying float wy;
varying vec3 wn;
varying vec3 lp;
varying vec3 wpos;
vec3 turn(vec4 q, vec3 v) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
void vertex() {
	kind = int(UV2.x * 32.0); int part = int(UV2.y * 4.0); lp = VERTEX;
	if (part == 1) { VERTEX = turn(q1, VERTEX) + t1.xyz; NORMAL = turn(q1, NORMAL); TANGENT = turn(q1, TANGENT); BINORMAL = turn(q1, BINORMAL); }
	else if (part == 2) { VERTEX = turn(q2, VERTEX) + t2.xyz; NORMAL = turn(q2, NORMAL); TANGENT = turn(q2, TANGENT); BINORMAL = turn(q2, BINORMAL); }
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wy = wpos.y; wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	int k = clamp(kind, 0, 31);
	vec2 at = vec2(fract(tint.a * 0.618), fract(tint.a * 0.377)); vec2 uv = UV + at;
	vec4 d = texture(detail, uv); vec4 nm = texture(normals, uv * 2.3); float smudge = texture(detail, UV * 0.31 + at * 1.7).b;
	vec4 b = base[k]; vec4 p = prop[k];
	bool lens = k == 9; bool milk = k == 20;
	vec3 c = (k == 8 || lens) ? tint.rgb : b.rgb;
	float metal = p.x; float rough = b.a; float ao = COLOR.r * COLOR.r; float open = smoothstep(0.10, 0.75, ao);
	c *= 1.0 + (d.r - 0.5) * p.y;
	rough += (d.r - 0.5) * 0.10 + (smudge - 0.5) * 0.24 * (1.0 - p.x * 0.5) + d.g * 0.18;
	// scratches catch the light, dust lies in the corners, hands polish the edges
	c = mix(c, c * 1.5 + 0.02, d.g * 0.45 * age * (lens || milk ? 0.25 : 1.0));
	c = mix(mix(c, vec3(0.13, 0.12, 0.10), 0.30 * age * (1.0 - p.x * 0.4)), c, clamp(open + 0.25, 0.0, 1.0));
	float chip = smoothstep(0.02, 0.10, COLOR.g * (0.34 + 0.52 * age) - (1.0 - d.a) * 0.62 + (smudge - 0.5) * 0.35);
	if (p.z > 0.0) { c = mix(c, vec3(0.44, 0.44, 0.45), chip * p.z); metal = mix(metal, 0.95, chip * p.z); rough = mix(rough, 0.40, chip * p.z); }
	else { float w = smoothstep(0.1, 0.9, COLOR.g) * -p.z * (0.4 + 0.6 * smudge); c = mix(c, c * 1.35 + 0.012, w); rough = mix(rough, rough * 0.62, w); }
	vec2 n = (p.w < 0.0 ? nm.ba : nm.rg) * 2.0 - 1.0; n *= abs(p.w);
	NORMAL_MAP = vec3(n * 0.5 + 0.5, 1.0); NORMAL_MAP_DEPTH = 1.0;
	float face = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec3 glow = vec3(0.0);
	vec2 bulb = COLOR.ba * 2.0 - 1.0; float core = exp(-1.7 * dot(bulb, bulb));
	if (lens) {                       // coloured plastic with a lamp behind it: brightest where one looks straight in
		float on = clamp(lit.a, 0.0, 1.0); c = mix(c * (0.30 + 0.35 * (1.0 - face)), c * 0.40, on);
		glow = lit.rgb * lit.a * (0.16 + 0.24 * pow(face, 1.7) + 0.90 * core * pow(face, 0.7)) * (0.86 + 0.28 * smudge); rough = clamp(rough, 0.10, 0.45);
	} else if (milk) {
		float on = clamp(lit.a * 2.0, 0.0, 1.0); c *= mix(vec3(1.0), lit.rgb * 0.40 + 0.015, on * 0.95); glow = lit.rgb * lit.a * (0.62 + 0.50 * core) * mix(0.55, 1.0, open);
	} else if (k == 21) glow = lit.rgb * lit.a;
	else if (k == 12) glow = c * 0.10 * level.y;                  // fluorescent paint of the trip flag
	c += hot * (0.10 * c + 0.006); glow += hot * c * 0.10;
	vec3 w = normalize(wn); float up = w.y;
	vec3 e = level.x * (sky_l + flash) * (0.86 + 0.24 * up) + level.y * mix(room_l2, room_l, smoothstep(48.4, 50.0, wy - g_tower_y)) * (0.80 + 0.42 * up) + level.z * lamp_l * (0.78 + 0.46 * up);
	e += screen_light(wpos, w);
	ALBEDO = c; METALLIC = metal; ROUGHNESS = clamp(mix(rough, 1.0, dull * 0.9), 0.05, 1.0); SPECULAR = 0.5 * (1.0 - 0.85 * dull);
	float sh = mix(0.10, 1.0, ao);
	IRRADIANCE = vec4(e * sh, 1.0);
	AO = mix(0.12, 1.0, open); AO_LIGHT_AFFECT = 0.55;
	EMISSION = glow;
}
