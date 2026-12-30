// Light inside the tower as it falls on people. The strengths (sky_l, room_l, room_l2, lamp_l, flash) are the same numbers the walls get from tower/tower_materials.gd;
// COLOR carries how open each point of the body is: r to the windows, g to the ceiling, b all round. People are round, so unlike the walls the light also has a direction.
global uniform float g_tower_y;      // height of the tower model above the ground
uniform vec3 sky_l = vec3(0.6, 0.7, 0.8);
uniform vec3 room_l = vec3(0.0);     // cab
uniform vec3 room_l2 = vec3(0.0);    // radar room and stair
uniform vec3 lamp_l = vec3(0.0);
uniform float flash = 0.0;
instance uniform vec3 level = vec3(1.0);      // how much of each light reaches this spot, from tower.light_at()
instance uniform vec3 window = vec3(0.0, 0.1, -1.0);   // towards the brightest windows (world); length 0 = the same all round
instance uniform vec3 lamp = vec3(0.0, -0.3, -1.0);    // towards the desk lamp and the screens (world)
varying float wy;
#include "res://tower/screens.gdshaderinc"

vec3 room_light(vec3 n, vec3 open, vec3 bleed) {
	float side = length(window); vec3 w = window / max(side, 1e-4);
	float d = dot(n, w); float day = mix(1.0, 0.30 + 1.05 * smoothstep(-0.55, 1.0, d) + 0.10 * n.y, clamp(side, 0.0, 1.0));
	float up = 0.34 + 0.66 * clamp(n.y * 0.62 + 0.42, 0.0, 1.0); float low = 0.12 + 1.10 * pow(clamp(dot(n, normalize(lamp)) * 0.6 + 0.4, 0.0, 1.0), 1.6);
	vec3 o = clamp(open, 0.0, 1.0); vec3 general = pow(vec3(o.b), bleed);
	vec3 a = (sky_l + flash) * level.r * day * pow(vec3(o.r), bleed); vec3 b = mix(room_l2, room_l, smoothstep(48.4, 50.0, wy - g_tower_y)) * level.g * up * mix(vec3(o.g), general, 0.35); vec3 c = lamp_l * level.b * low * general;
	// light that has bounced off the carpet and the desks
	vec3 e = (a + b + c) * 1.0; return e + (sky_l * level.r * 0.10 + room_l * level.g * 0.16 + sky_l * 0.05 + lamp_l * 0.05) * general * (0.6 - 0.4 * n.y) * vec3(1.0, 0.93, 0.84);
}
// Call this from fragment(): the light of the room and of the screens in front of the face and the hands.
#define inside_light(n, open, bleed) (room_light(n, open, bleed) + screen_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, n) * (open).b)
// One bright window or lamp as a mirror highlight for shapes the reflection probe is too blurred for
vec3 band_light(vec3 r) {
	float e = r.y; float glass = smoothstep(-0.04, 0.02, e) * smoothstep(0.52, 0.42, e); float a = atan(r.x, -r.z) * 8.0 / 6.2832; float post = smoothstep(0.015, 0.045, abs(fract(a) - 0.5));
	return sky_l * level.r * glass * post * 1.4 + room_l * level.g * smoothstep(0.86, 0.95, e) * 1.2;
}
