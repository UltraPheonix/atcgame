shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
// Spectacle lenses: only the reflection of the windows shows
#include "res://people/light.gdshaderinc"
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() { vec3 n = normalize((INV_VIEW_MATRIX * vec4(FRONT_FACING ? NORMAL : -NORMAL, 0.0)).xyz); vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz); float f = 0.045 + 0.7 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 5.0); ALBEDO = band_light(reflect(-v, n)) * f * vec3(0.85, 1.0, 0.92); ALPHA = 1.0; }
