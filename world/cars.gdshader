shader_type spatial;
render_mode world_vertex_coords, cull_back;
#include "res://world/land_common.gdshaderinc"
#include "res://world/cars.gdshaderinc"
varying vec3 vc; varying float vh;
void vertex() {
	vec3 o, fw, rt; vec3 sz = vec3(MODEL_MATRIX[0][0], MODEL_MATRIX[1][1], MODEL_MATRIX[2][2]); car_frame(INSTANCE_CUSTOM, o, fw, rt); vec3 l = VERTEX; // the instance transform is a pure scale
	vec3 up = vec3(0.0, 1.0, 0.0); VERTEX = o + rt * l.x + up * l.y - fw * l.z; NORMAL = normalize(rt * NORMAL.x + up * NORMAL.y - fw * NORMAL.z); vc = pow(COLOR.rgb, vec3(2.2)); vh = l.y / sz.y; v_sun = cloud_shade(o.xz);
}
void fragment() { // glass, dusty sills, a dark gap over the road
	float gl = smoothstep(0.52, 0.56, vh) * smoothstep(0.95, 0.90, vh); vec3 c = mix(vc, vec3(0.13, 0.12, 0.105), 0.32 * smoothstep(0.42, 0.12, vh)); c *= mix(0.25, 1.0, smoothstep(0.02, 0.16, vh)); ALBEDO = mix(c, vec3(0.02, 0.025, 0.03), gl * 0.85); ROUGHNESS = mix(0.24 + 0.4 * smoothstep(0.5, 0.1, vh), 0.08, gl); SPECULAR = mix(0.5, 0.8, gl);
}
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * LIGHT_COLOR * ATTENUATION / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0); }
