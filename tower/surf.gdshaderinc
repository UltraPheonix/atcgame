// The body of all interior surfaces; surf_in, surf_cloth, surf_wood, surf_metal and surf_carpet only switch parts of it on.
// Ambient light is baked per vertex (see tools/make_tower.py) in three parts which are mixed here at runtime:
// r = daylight through the windows, g = ceiling lights, b = desk lamps. Stored as square roots.
// UV is in metres. Textures come from tools/make_tower_surf.py, the direction of grain and brushing from tools/make_grain.py.
global uniform float g_tower_y;      // height of the tower model above the ground
#include "res://tower/screens.gdshaderinc"
uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D use_map : filter_linear_mipmap, repeat_enable, hint_default_transparent;   // r broad unevenness, g smears, b scratches, a specks
#ifdef FAMILY
// several surfaces in one mesh (tools/make_merge.py): which one stands in the alpha of the vertex colour, the lists come from tower_materials.gd
uniform vec4 pal_tint[16] : source_color;
uniform vec4 pal_a[16];              // uv_scale, rough, metal
uniform vec4 pal_b[16];              // bump, used, fuzz, polish
uniform int rimmed = -1;             // the one of them that rim means
varying flat int who;
#else
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0);
uniform float rough = 1.0;          // multiplies the roughness in tex_a.a
uniform float metal = 0.0;
uniform float bump = 1.0;
uniform float used = 0.0;           // how much of the use map shows
uniform float polish = 0.0;         // edges rubbed smooth and a little lighter
uniform float fuzz = 0.0;           // cloth: light caught by the pile at grazing angles
#endif
uniform float spec = 0.5;
uniform vec3 glow = vec3(0.0);      // emission colour
uniform float glow_tex = 0.0;       // 1 = emission follows the texture
uniform float untile = 0.0;         // 1 = hides the repetition of textures without a direction
uniform vec4 rim = vec4(0.0);       // front edge of the desks: distance from the middle of the room, width of the worn strip, height, strength
uniform vec4 seat[4];               // where people sit: x, z, reach, strength (room coordinates)
uniform vec2 core = vec2(0.0);      // where the tower stands
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l = vec3(0.0);     // cab
uniform vec3 room_l2 = vec3(0.0);    // radar room and stair
uniform vec3 lamp_l = vec3(0.0);
uniform vec3 edge_l = vec3(0.0);     // hidden strips: ceiling edge, platform step, above the keys (fourth baked part, in alpha when the model has it)
uniform float four = 0.0;            // 1 = the model has it
uniform vec3 fill = vec3(0.0);       // light that has met every wall twice: it reaches under the desks too, no corner is a hole
uniform float every_room = 0.0;      // 1 = these materials belong to one of the floors below, fill counts there
uniform vec3 sun_in = vec3(0.0);     // sunlight that has fallen through the windows and comes back from the floor
uniform vec2 sun_to = vec2(0.0);     // where in the room it lies
uniform float flash = 0.0;          // lightning
instance uniform vec3 level = vec3(1.0);   // movable things carry only occlusion; this is how much of each light reaches them
#ifdef WOOD
uniform sampler2D end_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D end_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
varying vec3 wp;
varying vec3 at;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; at = VERTEX;
#ifdef FAMILY
	who = clamp(int(COLOR.a * 255.0 + 0.5), 0, 15);
#endif
}

vec2 hash2(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }

void fragment() {
#ifdef FAMILY
	vec4 tint = pal_tint[who]; vec4 pa = pal_a[who]; vec4 pb = pal_b[who]; vec2 uv_scale = pa.xy; float rough = pa.z; float metal = pa.w; float bump = pb.x; float used = pb.y; float fuzz = pb.z; float polish = pb.w;
	bool worn = who == rimmed;
#else
	const bool worn = true;
#endif
	vec2 uv = UV * uv_scale;
	vec4 t; vec2 n;
	float foot = length(fwidth(VERTEX)) * 0.7;                    // size of a screen pixel on the surface, metres
	vec4 w = texture(use_map, UV * 0.77 + at.zx * 0.31);
	vec4 w2 = texture(use_map, UV.yx * 2.9 + at.yz * 0.7);              // the same marks at hair size
	float broad = texture(use_map, UV * 0.19 + at.xy * 0.13 + 0.37).r * 0.6 + w.r * 0.4 - 0.5;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float shade = 1.0; float shiny = metal;
#ifdef THING
	// scanned things: a roughness, n.b metal; leaves are cut out by a instead
	t = texture(tex_a, UV); vec3 nm = texture(tex_n, UV).xyz; n = nm.xy * 2.0 - 1.0; shiny = nm.z;
#ifdef LEAF
	ALPHA = t.a; ALPHA_SCISSOR_THRESHOLD = 0.42; t.a = 0.52; shiny = 0.0;
#endif
#elif defined(CARPET)
	// tiles of 50 cm, every second one turned by a quarter; each shows another piece of the yarn
	float cut = uv_scale.x * 0.5;                                            // how much of the picture one tile shows
	vec2 p = UV * 2.0; vec2 cell = floor(p); vec2 f = p - cell; vec2 h = hash2(cell + 7.0); float turn = step(0.5, fract((cell.x + cell.y) * 0.5));
	vec2 q = mix(f, f.yx, turn) * cut + h; vec2 gx = mix(dFdx(p), dFdx(p).yx, turn) * cut; vec2 gy = mix(dFdy(p), dFdy(p).yx, turn) * cut;
	t = textureGrad(tex_a, q, gx, gy); n = textureGrad(tex_n, q, gx, gy).xy * 2.0 - 1.0; n = mix(n, -n.yx, turn);
	vec2 rest = min(f, 1.0 - f) * 0.5; float seam = smoothstep(0.0002, 0.0017 + foot, min(rest.x, rest.y)); seam = mix(seam, 1.0, smoothstep(0.004, 0.02, foot));
	vec2 lean = (turn > 0.5 ? vec2(0.0, 1.0) : vec2(1.0, 0.0)) * (h.x > 0.5 ? 1.0 : -1.0);
	shade = mix(0.64, 1.0, seam) * (1.0 + 0.055 * (h.y - 0.5)) * (1.0 + 0.085 * dot(vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL)), lean));
#elif defined(WOOD)
	vec2 gx = dFdx(UV); vec2 gy = dFdy(UV);
	if (UV.y > 7.9) { t = textureGrad(end_a, UV * 5.0, gx * 5.0, gy * 5.0); n = textureGrad(end_n, UV * 5.0, gx * 5.0, gy * 5.0).xy * 2.0 - 1.0; }
	else { t = textureGrad(tex_a, uv, gx * uv_scale, gy * uv_scale); n = textureGrad(tex_n, uv, gx * uv_scale, gy * uv_scale).xy * 2.0 - 1.0; }
#else
	t = texture(tex_a, uv); n = texture(tex_n, uv).xy * 2.0 - 1.0;
	if (untile > 0.5) { // a second copy from another place, taking turns in patches
		float k = clamp((w.r - 0.5) * 3.0 + 0.5, 0.0, 1.0); vec2 o = uv * mat2(vec2(0.766, 0.643), vec2(-0.643, 0.766)) + vec2(0.37, 0.71);
		vec2 m = texture(tex_n, o).xy * 2.0 - 1.0; t = mix(t, texture(tex_a, o), k); n = mix(n, m * mat2(vec2(0.766, 0.643), vec2(-0.643, 0.766)), k);
	}
#endif
	n *= bump;
#ifdef CARPET
	float trod = (1.0 - COLOR.a) * (0.65 + 0.7 * clamp(broad + 0.5, 0.0, 1.0)); shade *= 1.0 + 0.16 * trod; n *= 1.0 - 0.6 * trod;      // where people walk the pile lies flat (tools/make_cab.py worn)
#endif
	vec3 c = t.rgb * tint.rgb * shade;
	float r = t.a * rough;
	// ---- use: hands and cloths bring every surface nearer to the same dull shine, scratches catch the light
	float greasy = w.g; float scr = w2.b * smoothstep(0.50, 0.72, w.r) * smoothstep(0.0016, 0.0005, foot);
	if (worn && (rim.w > 0.0 || seat[0].w > 0.0)) {
		vec2 a = abs(at.xz); float d = max(max(a.x, a.y), (a.x + a.y) * 0.70711); float near = 0.0;
		for (int i = 0; i < 4; i++) { vec2 v = (at.xz - seat[i].xy) / max(seat[i].z, 0.01); near = max(near, exp(-dot(v, v)) * seat[i].w); }
#ifdef CARPET
		near *= 0.55 + 0.9 * clamp(broad + 0.5, 0.0, 1.0); c = mix(c, c * 1.13 + 0.006, near); n *= 1.0 - 0.55 * near;     // pile pressed flat by feet and castors
#else
		if (rim.w > 0.0 && at.y > rim.z && at.y < rim.z + 0.4 && d > rim.x - 0.03) {
			float strip = 1.0 - smoothstep(0.0, rim.y, d - rim.x + 0.05 * broad); float lip = 1.0 - smoothstep(0.004, 0.020 + 0.016 * w.r, d - rim.x);
			float k = rim.w * (0.25 + 0.75 * near); greasy = max(greasy, strip * k * (0.75 + 0.8 * broad)); scr = min(scr * (1.0 + 3.0 * strip * k), 1.0);
			c = mix(c, c * 1.35 + 0.012, lip * k * 0.55); r = mix(r, r * 0.72, strip * k * 0.8);
		}
#endif
	}
	r = mix(r, 0.40, greasy * used * 0.42) + (broad * 0.16 + scr * 0.12) * used;
	c *= 1.0 + (broad * 0.10 - greasy * 0.035) * used; c += (c * 0.20 + 0.006) * scr * used * (1.0 - shiny);
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	c = mix(c, vec3(0.30, 0.285, 0.26), w2.a * 0.35 * used * clamp(wn.y, 0.0, 1.0));
	// ---- edges: where the surface turns within a few millimetres it is touched most
	if (polish > 0.0) {
		float bend = length(fwidth(NORMAL)) / max(length(fwidth(VERTEX)), 1e-5);
		float edge = smoothstep(110.0, 320.0, bend) * smoothstep(0.0032, 0.0012, foot) * (0.55 + 0.9 * (broad + 0.5)) * polish;
		c = mix(c, c * 1.35 + 0.010, clamp(edge, 0.0, 1.0)); r = mix(r, r * 0.68, clamp(edge, 0.0, 1.0)); n *= 1.0 - 0.6 * clamp(edge, 0.0, 1.0);
	}
	vec3 N = normalize(NORMAL * sqrt(max(1.0 - dot(n, n), 0.04)) + TANGENT * n.x + BINORMAL * n.y);
	// ---- light. The bake knows how much arrives but not from where; bumps need a direction: windows outwards, lamps from above
	// the eye gets used to the room: daylight is lifted most where there is little of it, and right under a lamp it closes down
	vec3 k = max(COLOR.rgb, vec3(0.0)); // edges can extrapolate below zero
	vec3 b = vec3(2.0 * k.r * sqrt(k.r), 5.0 * k.g * k.g / (1.0 + 2.2 * k.g * k.g), 3.0 * k.b * k.b) * level;
	vec2 out2 = wp.xz - core; vec3 win = mat3(VIEW_MATRIX) * normalize(vec3(out2 / max(length(out2), 0.5), 0.55)).xzy; vec3 up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	vec3 dn = N - NORMAL; vec3 turned = clamp(vec3(1.0) + vec3(dot(dn, win) * 1.5, dot(dn, up) * 1.5 + dot(dn, win) * 0.5, dot(dn, up) + dot(dn, win) * 0.8), vec3(0.25), vec3(1.9));
	if (level != vec3(1.0)) turned *= vec3(0.82 + 0.34 * dot(NORMAL, win), 0.86 + 0.28 * dot(NORMAL, up), 0.88 + 0.24 * dot(NORMAL, up));   // loose things have no light of their own in the bake
	vec3 b2 = b * turned;
	vec3 e = b2.r * (sky_l + flash) + b2.g * mix(room_l2, room_l, smoothstep(48.4, 50.0, wp.y - g_tower_y)) + b2.b * lamp_l;
	vec3 wN = (INV_VIEW_MATRIX * vec4(N, 0.0)).xyz; float cab = smoothstep(48.4, 50.0, wp.y - g_tower_y);
#ifndef FAMILY
	float hid = four > 0.5 ? COLOR.a * COLOR.a * (level != vec3(1.0) ? level.y : 1.0) : 0.0; e += hid * edge_l * cab;
#endif
	e += sun_in * cab * b.r * (0.62 - 0.38 * wn.y) * (1.0 + 0.55 * clamp(dot(wp.xz - core, sun_to) / 7.0, -1.0, 1.0));
	e += screen_light(wp, wN); // the lamps' share of what bounces about: in the cab, in the rooms below, in the floors
	vec3 back = mix(mix(room_l2 * 0.08, room_l * 0.05, every_room), room_l * 0.14 + lamp_l * 0.05, cab);
	e += (fill * max(cab, every_room) + back) * (0.75 + 0.25 * wn.y);
	NORMAL = N;
	ALBEDO = clamp(c, vec3(0.004), vec3(0.92));
	METALLIC = shiny;
	SPECULAR = spec;
	ROUGHNESS = clamp(r, 0.04, 1.0);
#ifdef METAL
	ANISOTROPY = -0.72;                 // brushed along u: the shine is drawn out across the scratches
#endif
	IRRADIANCE = vec4(e, 1.0);
	// reflections fade where little light arrives, otherwise corners under the desks would shine
	// the baked light is dark there already: darken only the reflection, never the light a second time
	AO = 1.0; SPECULAR = spec * mix(smoothstep(0.0, 0.05, max(e.r, max(e.g, e.b))), 1.0, shiny * 0.5);
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = glow * mix(vec3(1.0), t.rgb, glow_tex);
#ifdef CLOTH
	EMISSION += e * (c * 0.6 + 0.02) * fuzz * pow(1.0 - ndv, 3.0);
#endif
}
