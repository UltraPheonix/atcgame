shader_type spatial;
render_mode world_vertex_coords, cull_back;
#include "res://world/land_common.gdshaderinc"
#include "res://world/cars.gdshaderinc"
varying vec3 vc; varying float vh;
void vertex() {
	vec3 o, fw, rt; vec3 sz = vec3(MODEL_MATRIX[0][0], MODEL_MATRIX[1][1], MODEL_MATRIX[2][2]); car_frame(INSTANCE_CUSTOM, o, fw, rt); vec3 l = VERTEX; // the instance transform is a pure scale
	vec3 up = vec3(0.0, 1.0, 0.0); VERTEX = o + rt * l.x + up * l.y - fw * l.z; NORMAL = normalize(rt * NORMAL.x + up * NORMAL.y - fw * NORMAL.z); vc = pow(COLOR.rgb, vec3(2.2)); vh = l.y / sz.y; v_sun = cloud_shade(o.xz);
}
void fragment() { ALBEDO = mix(vc, vec3(0.02, 0.025, 0.03), smoothstep(0.52, 0.56, vh) * smoothstep(0.95, 0.90, vh) * 0.85); ROUGHNESS = 0.35; SPECULAR = 0.5; }
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * LIGHT_COLOR * ATTENUATION / PI * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0); }
