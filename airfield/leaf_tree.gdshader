shader_type spatial;
render_mode cull_disabled, specular_disabled, alpha_to_coverage;
// Crowns of the trees around the car parks: cards with leaves cut from the woodland atlas, lit as one soft round crown.
// INSTANCE_CUSTOM: r,g = tint, b = species (0 green, 1 lime, 2 gold, 3 rust), a = phase
global uniform float g_wetness;
global uniform vec2 g_wind;
global uniform float snow_cover;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying flat vec4 cu;
varying float dep;
void vertex() {
	cu = INSTANCE_CUSTOM; dep = COLOR.r; float w = length(g_wind); vec3 o = MODEL_MATRIX[3].xyz;
	VERTEX.xz += g_wind * 0.0035 * VERTEX.y * (0.6 + 0.4 * sin(TIME * (0.8 + cu.a) + o.x * 0.11 + VERTEX.x * 0.6)) + sin(TIME * vec2(2.7, 3.1) + VERTEX.zy * 1.9 + cu.a * 9.0) * 0.006 * min(w, 12.0);
}
void fragment() {
	vec2 cell = cu.b < 0.5 ? vec2(0.0, 0.0) : (cu.b < 1.5 ? vec2(0.5, 0.0) : (cu.b < 2.5 ? vec2(0.75, 0.0) : vec2(0.0, 0.25)));
	vec2 org = cu.b < 0.5 ? vec2(0.045, 0.062) : (cu.b < 1.5 ? vec2(0.050, 0.030) : (cu.b < 2.5 ? vec2(0.065, 0.068) : vec2(0.060, 0.040)));
	vec2 uv = cell + org + UV * vec2(0.140, 0.108); vec4 c = texture(atlas, uv);
	vec2 dx = dFdx(uv) * 2048.0, dy = dFdy(uv) * 2048.0; float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy)) + 1e-6));
	float r = length(UV - 0.5) * 2.0; ALPHA = clamp(c.a * (1.0 + mip * 0.35), 0.0, 1.0) * smoothstep(1.02, 0.72, r); ALPHA_SCISSOR_THRESHOLD = 0.40; ALPHA_ANTIALIASING_EDGE = 0.30; ALPHA_TEXTURE_COORDINATE = uv * 2048.0;
	vec3 col = c.rgb * vec3(cu.r, cu.g, 1.0) * 1.25; col *= mix(0.38, 1.12, dep) * (1.0 - 0.25 * g_wetness);
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz; col = mix(col, vec3(0.80, 0.84, 0.90), snow_cover * smoothstep(0.1, 0.8, dot(NORMAL, up)) * 0.8);
	ALBEDO = col; ROUGHNESS = 0.95; AO = mix(0.35, 1.0, dep); AO_LIGHT_AFFECT = 0.35; NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
}
void light() {
	float nl = dot(NORMAL, LIGHT); float wrap = clamp((nl + 0.35) / 1.35, 0.0, 1.0); float thru = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0) * 0.6 * clamp(0.5 - nl * 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += (vec3(wrap * wrap * 0.35 + wrap * 0.60) + thru * vec3(1.15, 1.05, 0.55)) * (LIGHT_IS_DIRECTIONAL ? mix(0.25, 1.0, ATTENUATION) : ATTENUATION * 0.6) * LIGHT_COLOR / PI;
}
