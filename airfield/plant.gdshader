shader_type spatial;
// Trees and bushes made from scans (tools/make_plants.py), near ones as leaves, far ones as three crossed cards, and tufts of grass.
// INSTANCE_CUSTOM: r, g = tint, b = autumn (0 green, 1 gold, 2 rust, 3 = dry grass), a = chance. COLOR.r = how much sky a leaf sees.
render_mode cull_disabled, specular_disabled, alpha_to_coverage;
global uniform float g_wetness; global uniform vec2 g_wind; global uniform float snow_cover;
uniform sampler2D pic : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bark = 0.0;       // 1 = trunk
uniform float card = 0.0;       // 1 = far card: the light in the crown is already in the picture
uniform float sway = 1.0;
uniform float tex_px = 1024.0;
uniform float lot = 0.0;        // 1 = far cards of all kinds in one MultiMesh: the mesh is one square metre and INSTANCE_CUSTOM.b also says which kind, 4 for each row of the picture
uniform vec2 sizes[3];          // width and height of each kind
varying flat vec4 cu; varying float dep;
void vertex() {
	cu = INSTANCE_CUSTOM;
	if (lot > 0.5) {      // a round crown: the normals point away from its middle
		float row = floor(cu.b * 0.25 + 0.01); cu.b -= row * 4.0; vec2 wh = sizes[int(row)]; VERTEX *= vec3(wh.x, wh.y, wh.x); NORMAL = normalize(VERTEX - vec3(0.0, wh.y * 0.24, 0.0)); UV.y = (row + UV.y) / 3.0;
	}
	dep = mix(COLOR.r, 1.0, card); vec3 o = MODEL_MATRIX[3].xyz; float w = length(g_wind);
	VERTEX.xz += sway * (g_wind * 0.0030 * VERTEX.y * (0.6 + 0.4 * sin(TIME * (0.8 + cu.a) + o.x * 0.11 + VERTEX.x * 0.6)) + (1.0 - bark) * (1.0 - card) * sin(TIME * vec2(2.7, 3.1) + VERTEX.zy * 1.9 + cu.a * 9.0) * 0.006 * min(w, 12.0));
}
void fragment() {
	vec4 c = texture(pic, UV); vec3 col = c.rgb;
	if (bark < 0.5) {
		vec2 dx = dFdx(UV) * tex_px, dy = dFdy(UV) * tex_px; float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy)) + 1e-6));
		ALPHA = clamp(c.a * (1.0 + mip * 0.45), 0.0, 1.0); ALPHA_SCISSOR_THRESHOLD = 0.42; ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = UV * tex_px;
		float green = smoothstep(0.0, 0.05, col.g - col.r * 0.80); vec3 fall = cu.b < 0.5 ? vec3(0.72, 0.86, 1.15) : (cu.b < 1.5 ? vec3(1.75, 1.12, 1.0) : (cu.b < 2.5 ? vec3(1.55, 0.62, 0.8) : vec3(1.75, 1.35, 1.7))); col *= mix(vec3(1.0), fall, green * card + (1.0 - card)) * vec3(cu.r, cu.g, 1.0) * mix(0.86, 0.90, card);
	}
	if (card > 0.5) col *= mix(0.55, 1.10, 1.0 - UV.y * 3.0 + floor(UV.y * 3.0));      // a crown is dark at its foot, and dark where the next one stands
	col *= mix(0.40, 1.08, dep) * (1.0 - 0.25 * g_wetness); vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	col = mix(col, vec3(0.80, 0.84, 0.90), snow_cover * smoothstep(0.1, 0.8, dot(NORMAL, up)) * 0.8);
	ALBEDO = col; ROUGHNESS = 0.95; AO = mix(0.35, 1.0, dep); AO_LIGHT_AFFECT = 0.35; if (bark < 0.5 && !FRONT_FACING) NORMAL = -NORMAL;    // the normals of the crown point outwards on both sides of a leaf
}
void light() {
	float nl = dot(NORMAL, LIGHT); float soft = mix(0.35, 0.0, bark); float wrap = clamp((nl + soft) / (1.0 + soft), 0.0, 1.0); float thru = (1.0 - bark) * pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * 0.35 * clamp(0.5 - nl * 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += (vec3(wrap) + thru * vec3(1.15, 1.05, 0.55)) * (LIGHT_IS_DIRECTIONAL ? mix(0.18, 1.0, ATTENUATION) : ATTENUATION * 0.6) * LIGHT_COLOR / PI;
}
