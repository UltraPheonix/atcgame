// Vehicles follow baked road centrelines. COLOR.rgb tint; INSTANCE_CUSTOM = path row, start 0..1, lane offset (m, sign = direction), speed (m/s, signed)
uniform sampler2D paths : filter_nearest, repeat_disable;
uniform float path_len[8];
uniform float t = 0.0;
void car_frame(vec4 cu, out vec3 o, out vec3 fw, out vec3 rt) {
	int row = int(cu.x); float len = path_len[row]; float s = fract(cu.y + t * cu.w / len) * 510.0; int i = int(s); float f = s - float(i);
	vec3 a = texelFetch(paths, ivec2(i, row), 0).xyz, b = texelFetch(paths, ivec2(i + 1, row), 0).xyz; o = mix(a, b, f); fw = normalize(b - a); vec3 side = normalize(vec3(-fw.z, 0.0, fw.x)); o += side * cu.z; if (cu.w < 0.0) fw = -fw; rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
}
