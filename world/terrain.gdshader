shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// Land from the flat airfield out to the mountains. Colours are baked (land_near/land_far); this adds grass, mowing, rows, rock, wetness, snow and lamp light.
#include "res://world/land_common.gdshaderinc"
#include "res://world/murk.gdshaderinc"
#include "res://world/photo.gdshaderinc"
global uniform float g_night;
global uniform float g_wetness;
global uniform vec2 g_wind; global uniform vec3 g_blown;
uniform sampler2D land_near : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D land_far : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask_near : filter_linear_mipmap, repeat_disable;
uniform sampler2D mask_far : filter_linear_mipmap, repeat_disable;
uniform sampler2D edges : filter_linear, repeat_disable;   // distance to the pavement: sqrt(m / 40)
uniform sampler2D fringe : filter_linear_mipmap_anisotropic, repeat_disable;   // business park: R asphalt, G paint, B shrubs
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
// photographs: a lawn from above, dry stalks on soil, a meadow from a drone, a gravelly verge from a drone, loose gravel. _s = tiles per metre
uniform sampler2D turf_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform sampler2D turf_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; uniform float turf_s = 0.7143;
uniform sampler2D straw_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform sampler2D straw_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; uniform float straw_s = 0.5;
uniform sampler2D gravel_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform sampler2D gravel_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; uniform float gravel_s = 0.5;
uniform sampler2D meadow_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform float meadow_s = 0.01111;
uniform sampler2D verge_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable; uniform float verge_s = 0.06667;
global uniform float snow_cover;
uniform vec4 ceiling = vec4(0.5, 0.5, 0.5, 9000.0);   // colour of the cloud deck, its height: hilltops vanish into it
uniform vec3 lamp_color : source_color = vec3(1.0, 0.68, 0.38);
varying vec3 wp;
varying vec3 v_n;       // the direction with every blade and tuft in it, for the lamps and the sun

void vertex() { wp = VERTEX; }

uniform vec4 grain_eye = vec4(0.0, 82.0, 92.0, 1.0);   // the tower cab: grass and tufts are drawn upright as seen from here; w = strength
float hash1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
vec2 rot(vec2 p, float a) { float c = cos(a), s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }

void fragment() {
	v_sun = cloud_shade(wp.xz);      // per pixel: the triangles are far too big for the edge of a cloud
	vec2 p = wp.xz; float d = length(wp - CAMERA_POSITION_WORLD); vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float m = max(abs(p.x), abs(p.y)); float far_w = smoothstep(5400.0, 5950.0, m);
	vec3 col = vec3(0.0); vec4 mk = vec4(0.0); vec4 mf = vec4(0.5, 0.5, 0.0, 0.0);
	if (far_w < 1.0) { vec2 uv = p / 12000.0 + 0.5; mk = texture(mask_near, uv); if (mk.a < 0.995 || far_w > 0.0) col = texture(land_near, uv).rgb; }      // on the airfield the lawn covers it
	if (far_w > 0.0) {
		vec2 uv = p / 64000.0 + 0.5; col = mix(col, texture(land_far, uv).rgb, far_w); mf = texture(mask_far, uv); vec2 n2 = mf.rg * 2.0 - 1.0;
		nw = normalize(mix(nw, vec3(n2.x, sqrt(max(0.05, 1.0 - dot(n2, n2))), n2.y), far_w * 0.85)); mk = mix(mk, vec4(mf.b, 0.0, 0.0, 0.0), far_w);
	}
	float air = mk.a * (1.0 - far_w); vec3 yard = vec3(0.0); float park = 0.0;
	vec2 fu = (p - vec2(-1700.0, 690.0)) / vec2(3400.0, 620.0);
	if (fu.x > 0.0 && fu.x < 1.0 && fu.y > 0.0 && fu.y < 1.0) { vec2 b = min(fu, 1.0 - fu) * vec2(3400.0, 620.0); park = smoothstep(0.0, 26.0, b.x) * smoothstep(0.0, 14.0, fu.y < 0.5 ? 14.0 : b.y); yard = texture(fringe, fu).rgb * park; air = max(air, park); }
	// NORMAL and ROUGHNESS are all that the pass before the picture needs (for the soft shade and the mirrors). They stay free of the grass, so that pass need not work it out
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz); ROUGHNESS = mix(0.95, 0.62, g_wetness * (1.0 - snow_cover));
	// layered detail at unrelated scales and angles: nothing repeats visibly
	// what weighs nothing out there is not read
	float near_k = 1.0 - smoothstep(900.0, 4000.0, d); bool lawn = air > 0.01; vec4 a1 = vec4(0.5), a4 = vec4(0.5);
	vec4 a2 = texture(detail, rot(p, 1.9) / 173.0); vec4 a3 = texture(detail, rot(p, 2.7) / 1130.0); if (near_k > 0.0 || lawn) a1 = texture(detail, rot(p, 0.4) / 31.0); if (d < 700.0 || lawn) a4 = texture(detail, rot(p, 0.9) / 6.1);
	float v = (a1.r - 0.5) * 0.42 * near_k + (a2.g - 0.5) * 0.34 + (a3.g - 0.5) * 0.24 + (a4.r - 0.5) * 0.30 * (1.0 - smoothstep(150.0, 700.0, d));
	// the meadow photo carries the picture in the middle distance: once at its true size, once four times finer
	vec2 px = dFdx(p), py = dFdy(p); vec2 sa, sb; float sf; photo_pair(a3.g, sa, sb, sf); vec2 slope = vec2(0.0); float close_up = 1.0 - smoothstep(110.0, 190.0, d);
	vec3 wide = vec3(1.0); if (near_k > 0.0 || lawn) wide = photo_a(meadow_a, rot(p, 0.5) * meadow_s, rot(px, 0.5) * meadow_s, rot(py, 0.5) * meadow_s, sa, sb, sf).rgb;
	col *= 1.0 + v * mix(0.55, 0.6, air); col *= mix(vec3(1.0), wide, 0.55 * near_k * (1.0 - air) * (1.0 - 0.6 * mk.r));
	if (lawn) {
		vec3 finer = photo_tone(meadow_a, rot(p, 2.3) * meadow_s * 3.9, rot(px, 2.3) * meadow_s * 3.9, rot(py, 2.3) * meadow_s * 3.9);
		// airfield turf in early autumn. Order comes from the mower: fields cut on different days, long passes, straight edges. Soil and wheels disturb it
		vec3 V = normalize(CAMERA_POSITION_WORLD - wp); vec4 a6 = texture(detail, rot(p, 2.2) / 74.0); vec4 a7 = texture(detail, rot(p, 1.3) / 420.0);
		vec2 eu = (p - vec2(-2350.0, -1280.0)) / vec2(4700.0, 1960.0); float ed = 40.0;
		if (eu.x > 0.0 && eu.x < 1.0 && eu.y > 0.0 && eu.y < 1.0) { float q = texture(edges, eu).r; ed = q * q * 40.0; }
		// close to the eye: single blades, stalks and stones. Uncut grass is the same lawn with longer blades
		vec4 blade = vec4(1.0, 1.0, 1.0, 0.5), stalk = blade, stone = blade; vec2 bn = vec2(0.0), kn = vec2(0.0), gn = vec2(0.0); float long_ = 0.0;
		float rag = ed + (a1.g - 0.5) * 2.6 + (a4.g - 0.5) * 1.1;
		// which field, and how long ago it was cut: 0 this morning .. 1 left for hay. The strip beside a runway is always short
		float zone = step(-800.0, p.y) + step(-700.0, p.y) + step(-500.0, p.y) + step(-400.0, p.y) + step(-220.0, p.y) + step(-150.0, p.y);
		float fx = p.x / 330.0 + 0.36 * sin(p.x / 560.0 + zone * 2.1) + zone * 0.37; float fi = floor(fx); float fe = max(0.004, fwidth(fx) * 1.5);
		float cut = mix(hash1(fi + zone * 17.0), hash1(fi + 1.0 + zone * 17.0), smoothstep(1.0 - fe, 1.0, fract(fx)));
		float rz = min(abs(p.y + 400.0), abs(p.y + 800.0)); float rzw = max(0.5, fwidth(p.y) * 1.5); float strip = 1.0 - smoothstep(74.0 - rzw, 74.0 + rzw, rz); cut = mix(cut, 0.12, strip * step(abs(p.x), 1900.0));
		// between the strips nobody lands: there the hay stands until June and again until autumn, with a wandering edge
		float heart = smoothstep(17.0, 23.0, ed + (a2.g - 0.5) * 14.0 + (a1.g - 0.5) * 4.0) * (1.0 - strip) * smoothstep(0.34, 0.46, a7.g * 0.55 + a3.b * 0.45); cut = mix(cut, 0.92, heart);
		float tall = smoothstep(0.55, 0.80, cut); float field = hash1(fi * 3.1 + zone * 29.0) - 0.5;
		if (close_up > 0.0) {
			vec2 ta, tb; float tf, tg; photo_pair(a2.g, ta, tb, tf); tg = tf; float ts = turf_s * (tall > 0.5 ? 0.55 : 1.0);
			blade = photo_a(turf_a, p * ts, px * ts, py * ts, ta, tb, tf); bn = photo_n(turf_n, p * ts, px * ts, py * ts, ta, tb, tf) * mix(0.75, 1.25, tall);
			if (ed < 16.0 || a7.g > 0.45) { tf = tg; stalk = photo_a(straw_a, p * straw_s, px * straw_s, py * straw_s, ta, tb, tf); kn = photo_n(straw_n, p * straw_s, px * straw_s, py * straw_s, ta, tb, tf); }
			if (ed < 3.0) { tf = tg; stone = photo_a(gravel_a, p * gravel_s, px * gravel_s, py * gravel_s, ta, tb, tf); gn = photo_n(gravel_n, p * gravel_s, px * gravel_s, py * gravel_s, ta, tb, tf); }
			blade.rgb = mix(vec3(1.0), blade.rgb * mix(0.72, 1.22, blade.a), close_up); stalk.rgb = mix(vec3(1.0), stalk.rgb, close_up); stone.rgb = mix(vec3(1.0), stone.rgb, close_up);
			rag += (blade.a - 0.5) * 0.7 * close_up;                                                                  // tufts reach over the edge
		}
		// blades stand up: far off you look at their sides, so the grain keeps its size in the eye instead of smearing into streaks (measured from the tower)
		vec2 er = p - grain_eye.xz; float el = length(er); vec2 gu = vec2(atan(er.y, er.x) * 3.8197, grain_eye.y / max(el, 1.0) * 2.7); float up_g = smoothstep(140.0, 420.0, el) * grain_eye.w;
		vec4 tuft = vec4(0.5); if (up_g > 0.0) tuft = textureGrad(detail, gu, vec2(length(vec2(dFdx(er.x) * er.y - dFdx(er.y) * er.x, dFdy(er.x) * er.y - dFdy(er.y) * er.x)) / max(el * el, 1.0) * 3.8197, 0.0), vec2(0.0, fwidth(gu.y)));
		// soil: damp hollows, dry rises whose edge is ragged and not a blur
		float mott = a2.g * 0.36 + a7.g * 0.38 + a3.g * 0.26; float close = 1.0 - smoothstep(350.0, 1100.0, d); float ragd = ((a6.r - 0.5) * 0.34 + (a1.r - 0.5) * 0.22) * mix(0.35, 1.0, close) + (tuft.r - 0.5) * 0.30 * up_g;
		float dry = smoothstep(0.50, 0.66, mott + ragd * 0.8); float damp = smoothstep(0.44, 0.30, mott + ragd * 0.5);
		vec3 fresh = vec3(0.112, 0.142, 0.046), grown = vec3(0.066, 0.102, 0.026), hay = vec3(0.118, 0.118, 0.050), straw = vec3(0.226, 0.194, 0.100);
		vec3 turf = mix(fresh, grown, smoothstep(0.10, 0.55, cut)); turf = mix(turf, hay, tall); turf = mix(turf, straw, dry * mix(0.40, 0.56, tall)); turf *= 1.0 - damp * vec3(0.30, 0.20, 0.30);
		turf *= 0.93 + 0.28 * (a3.b - 0.4) + 0.10 * (a7.r - 0.5); turf *= vec3(1.0 + field * 0.34, 1.0 + field * 0.14, 1.0 + field * 0.05);      // each field was sown and fed on its own
		float grain = (a6.r - 0.5) * 0.14 * mix(0.25, 1.0, close) + (a1.r - 0.5) * 0.16 * (1.0 - smoothstep(400.0, 1200.0, d)) + (a4.r - 0.5) * 0.10 * (1.0 - smoothstep(180.0, 700.0, d));
		grain += ((tuft.r - 0.5) * 0.40 + (tuft.b - 0.5) * 0.16) * up_g * mix(0.75, 1.25, tall);
		turf *= 1.0 + grain; turf = mix(turf, turf * vec3(1.26, 1.07, 0.80), clamp(grain * 1.4, 0.0, 0.55));                // tips are paler than the shade between them
		turf *= mix(vec3(1.0), wide, 0.80) * mix(vec3(1.0), finer, 0.70 * (1.0 - 0.6 * close_up)); vec3 wild = mix(blade.rgb, stalk.rgb, clamp(dry * 0.7, 0.0, 1.0)); turf *= wild; slope = mix(bn, kn, dry * 0.7) * close_up;
		// mower: laps around the pavement first, then long passes along the runways. The cut leans away or towards the eye, so the bands flip with the view
		float lap = ed / 5.4; float lw = fwidth(lap); float along = 1.0 - smoothstep(21.0, 24.0, ed);
		float sw = (p.y + (a3.r - 0.5) * 3.0 + mod(fi, 2.0) * 5.5) / 6.4; float fw = fwidth(sw);
		float b1 = clamp(sin(lap * 6.28318) * 2.0, -1.0, 1.0) * (1.0 - smoothstep(0.25, 0.70, lw)); float b2 = clamp(sin(sw * 3.14159) * 2.6, -1.0, 1.0) * (1.0 - smoothstep(0.35, 0.95, fw));
		float b3 = clamp(sin(sw * 0.52360) * 3.0, -1.0, 1.0) * (1.0 - smoothstep(1.6, 4.0, fw));                             // the same gang of mowers comes back six passes further on: still there from the tower
		float dirn = clamp(-V.x * 1.6 + 0.55, -1.0, 1.0) * 0.5 + 0.5; float keen = (1.0 - tall) * (1.15 - 0.8 * cut) * (0.6 + 0.8 * a7.r);
		turf *= 1.0 + (b1 * 0.20 * along + (b2 * 0.20 * dirn + b3 * 0.22) * (1.0 - along)) * keen;
		// thin rows of cut hay between the passes, on the fields cut a day or two ago
		float row = abs(fract(sw * 0.5 + 0.25) - 0.5) * 12.8; float rw = max(0.45, fw * 6.4); float hayrow = smoothstep(0.22, 0.30, cut) * (1.0 - smoothstep(0.42, 0.50, cut));
		turf = mix(turf, straw * 1.10, (1.0 - smoothstep(0.0, rw, row)) * min(1.0, 0.9 / rw) * (0.35 + 0.65 * smoothstep(0.35, 0.60, a6.g)) * hayrow * 0.75 * (1.0 - along));
		// ruts of the inspection car, and tractors cutting corners
		float tk = p.y + (a3.b - 0.5) * 26.0 + (a2.g - 0.5) * 4.0; float tw = max(0.35, fwidth(tk) * 0.75); float tr = (1.0 - smoothstep(0.0, tw, abs(abs(mod(tk, 97.0) - 48.5) - 1.1))) * smoothstep(0.42, 0.60, a3.r) * min(1.0, 0.6 / tw);
		float rut = (1.0 - smoothstep(0.0, max(0.30, lw * 4.0), abs(abs(ed - 4.6) - 0.95))) * smoothstep(0.35, 0.62, a7.b) * min(1.0, 0.7 / max(0.30, lw * 4.0)); vec3 soil = vec3(0.158, 0.128, 0.086) * (0.75 + 0.5 * a4.b);
		turf = mix(turf, soil, max(tr * 0.40, rut * 0.45));
		// beside the pavement: bare soil and grit, then a scorched strip, then a lush line fed by the run-off
		float bare = 1.0 - smoothstep(0.15, 1.7 + 2.6 * smoothstep(0.50, 0.66, a7.b * 0.6 + a3.r * 0.4), rag); float worn = smoothstep(0.46, 0.62, a7.b * 0.6 + a3.r * 0.4); float burnt = (1.0 - smoothstep(1.2, mix(6.0, 13.0, worn), rag + (a2.r - 0.5) * 5.0)) * (1.0 - bare); float patch_ = smoothstep(0.70, 0.86, a6.b * 0.55 + a2.b * 0.45);       // mole hills and thin spots
		vec3 grit = vec3(1.0); if (max(bare, max(burnt, patch_)) > 0.0) grit = photo_tone(verge_a, rot(p, 0.3) * verge_s, rot(px, 0.3) * verge_s, rot(py, 0.3) * verge_s); soil *= grit * stalk.rgb; float lush = smoothstep(4.5, 7.0, rag) * (1.0 - smoothstep(8.5, 13.0, rag));
		turf = mix(turf, turf * vec3(0.72, 0.90, 0.70), lush * 0.60); turf = mix(turf, straw * (0.85 + 0.5 * (a4.r - 0.3)), burnt * 0.80) * mix(vec3(1.0), grit, burnt * 0.6); turf = mix(turf, soil * 1.10, bare * 0.85); slope = mix(slope, kn * close_up, bare);
		float loose = (1.0 - smoothstep(0.25, 0.75, ed + (a1.g - 0.5) * 0.7 - (stone.a - 0.5) * 0.35)) * smoothstep(0.30, 0.55, a7.g + a1.b * 0.2); turf = mix(turf, vec3(0.200, 0.190, 0.172) * stone.rgb, loose * 0.9); slope = mix(slope, gn * close_up, loose);   // chips that the sweeper threw out
		turf = mix(turf, soil, patch_ * 0.45);
		float gust = texture(detail, (p - g_blown.xy * 1.2) / 160.0).g;
		turf *= 1.0 + (gust - 0.5) * mix(0.10, 0.26, tall) * clamp(length(g_wind) / 9.0, 0.0, 1.0) * (1.0 - g_wetness * 0.6);
		turf = mix(turf, dot(turf, vec3(0.3, 0.6, 0.1)) * vec3(1.06, 1.05, 0.62), 0.22 * smoothstep(700.0, 2400.0, d));     // seen edge-on only the pale tips are left
		col = mix(col, max(turf, vec3(0.004)), air);
	}
	if (park > 0.0) {
		vec3 tar = mix(vec3(0.088, 0.088, 0.092), vec3(0.150, 0.146, 0.140), a2.g) * (0.80 + 0.40 * a4.r); tar *= 1.0 - 0.30 * smoothstep(0.62, 0.85, a1.b);
		col = mix(col, tar, yard.r); col = mix(col, vec3(0.62), yard.g * 0.85); col = mix(col, vec3(0.030, 0.048, 0.016) * (0.6 + 0.9 * a4.r), yard.b * 0.92);
	}
	// bare rock with triplanar detail on steep ground
	float steep = smoothstep(0.30, 0.55, 1.0 - nw.y);
	if (steep > 0.01) {
		vec3 b = abs(nw); b /= b.x + b.y + b.z; float sc = mix(38.0, 310.0, far_w); float r = texture(detail, wp.zy / sc).b * b.x + texture(detail, wp.xz / sc).b * b.y + texture(detail, wp.xy / sc).b * b.z;
		col *= mix(1.0, 0.55 + 0.9 * r, steep * 0.8);
	}
	// woods read as canopy rather than paint
	float fo = mk.r; col *= 1.0 - fo * 0.30 * (1.0 - a1.b) * near_k; 
	float bump = (a2.r - 0.5) * 0.7 * fo + (a1.r - 0.5) * 0.25 * near_k; nw = normalize(nw + vec3(bump + slope.x * 0.85, 0.0, (a2.b - 0.5) * 0.6 * fo + slope.y * 0.85));
	float snow = clamp(max(mf.a * far_w, clamp(snow_cover * 1.7 - 0.7 * a2.r - 0.12 * (1.0 - a3.r), 0.0, 1.0) * smoothstep(0.35, 0.65, nw.y) * (0.90 + 0.35 * (a2.g - 0.3)) * (1.0 - fo * 0.55)), 0.0, 1.0);
	col = mix(col, vec3(0.78, 0.84, 0.92) * (0.92 + 0.16 * a2.r), snow_cover > 0.0 ? snow : 0.0);
	float wet = g_wetness * (1.0 - snow); col *= 1.0 - 0.34 * wet;
	ALBEDO = col; v_n = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	SPECULAR = mix(0.25, 0.40, wet); 
	AO = 1.0 - 0.35 * fo; AO_LIGHT_AFFECT = 0.4;
	float lamps = mk.g; EMISSION = lamp_color * lamps * lamps * g_night * 0.060 * (0.6 + 0.8 * a2.r) * (0.4 + col * 4.0);
	EMISSION += murk(wp, CAMERA_POSITION_WORLD);
	float inc = smoothstep(-40.0, 110.0, wp.y - ceiling.w + (a3.g - 0.5) * 150.0); if (inc > 0.0) { ALBEDO *= 1.0 - inc; SPECULAR *= 1.0 - inc; EMISSION = mix(EMISSION, ceiling.rgb, inc); }
}

void light() {
	float nl = clamp(dot(v_n, LIGHT), 0.0, 1.0); nl = mix(nl, sqrt(nl) * 0.72, 0.45);   // blades stand up: low sun lights a meadow more than a flat sheet
	float thru = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * sqrt(nl) * 0.55;            // and shines through them when you look towards it
	DIFFUSE_LIGHT += (vec3(nl) + thru * vec3(0.95, 1.10, 0.45)) * ATTENUATION * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0);
	if (g_wetness > 0.01) { vec3 H = normalize(LIGHT + VIEW); SPECULAR_LIGHT += pow(clamp(dot(v_n, H), 0.0, 1.0), 40.0) * 0.10 * g_wetness * ATTENUATION * LIGHT_COLOR * nl; }
}
